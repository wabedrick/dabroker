<?php

namespace App\Services;

use App\Enums\MarketplaceFeature;
use App\Models\MarketplaceOffer;
use App\Models\MarketplaceSubscription;
use App\Models\ModerationLog;
use App\Models\User;
use Illuminate\Support\Facades\DB;

class MarketplaceSubscriptionService
{
    public function startTrial(User $user, string $country, string $code): MarketplaceSubscription
    {
        return DB::transaction(function () use ($user, $country, $code) {
            $user = User::whereKey($user->id)->lockForUpdate()->firstOrFail();
            abort_if($user->hasLegacyListingRole(), 403, 'Complete the legacy account review first.');
            $market = DB::table('marketplace_countries')->where('code', $country)->where('active', true)->first();
            abort_unless($market, 404);
            abort_unless(app(MarketplaceRollout::class)->enabled(MarketplaceFeature::SubscriptionPurchases, $country), 409, 'Subscriptions are not enabled in this market.');
            $offer = MarketplaceOffer::where('country_code', $country)->where('code', $code)
                ->where('kind', 'owner_plan')->where('active', true)->firstOrFail();
            $days = (int) ($offer->terms['trial_days'] ?? 0);
            abort_unless($days > 0, 409, 'This plan has no free trial.');
            $history = MarketplaceSubscription::where('user_id', $user->id)->where('country_code', $country)->whereNull('organization_id');
            abort_if((clone $history)->whereNotNull('trial_started_at')->exists(), 409, 'A trial has already been used in this market.');
            abort_if((clone $history)->entitled()->exists(), 409, 'An existing subscription still provides access.');
            $start = now();
            $end = $start->copy()->addDays($days);
            $subscription = MarketplaceSubscription::create([
                'user_id' => $user->id, 'country_code' => $country, 'plan_code' => $offer->code,
                'plan_name' => $offer->name, 'currency' => $market->currency,
                // A trial never authorizes a charge or automatic renewal.
                'price_minor' => 0, 'terms' => $offer->terms, 'status' => 'trialing',
                'starts_at' => $start, 'ends_at' => $end, 'grace_ends_at' => $end,
                'trial_started_at' => $start,
            ]);
            $this->audit($subscription, $user, 'subscription_trial_started');

            return $subscription;
        }, 3);
    }

    public function cancel(User $user, MarketplaceSubscription $subscription): MarketplaceSubscription
    {
        return DB::transaction(function () use ($user, $subscription) {
            abort_unless((int) $subscription->user_id === (int) $user->id, 403);
            User::whereKey($user->id)->lockForUpdate()->firstOrFail();
            $payment = \App\Models\MarketplacePaymentIntent::where('subscription_id', $subscription->id)->lockForUpdate()->first();
            $current = MarketplaceSubscription::whereKey($subscription->id)->lockForUpdate()->firstOrFail();
            abort_unless((int) $current->user_id === (int) $user->id, 403);
            abort_if($payment?->provider === 'marzpay_sandbox' && $payment->status === 'pending',
                409, 'Reconcile this MarzPay sandbox payment before cancelling. No provider cancellation has been requested.');
            if (! $current->cancelled_at) {
                $current->update(['cancelled_at' => now()]);
                if ($current->status === 'pending') {
                    $current->update(['status' => 'cancelled']);
                    $payment?->update(['status' => 'cancelled']);
                }
                $this->audit($current, $user, 'subscription_cancelled');
            }

            return $current;
        }, 3);
    }

    private function audit(MarketplaceSubscription $subscription, User $user, string $action): void
    {
        ModerationLog::create([
            'moderatable_type' => MarketplaceSubscription::class, 'moderatable_id' => $subscription->id,
            'performed_by' => $user->id, 'action' => $action,
            'meta' => ['subscription' => $subscription->public_id, 'country_code' => $subscription->country_code],
        ]);
    }
}
