<?php

namespace App\Services;

use App\Enums\MarketplaceFeature;
use App\Models\MarketplaceOffer;
use App\Models\MarketplacePaymentIntent;
use App\Models\MarketplaceSubscription;
use App\Models\ModerationLog;
use App\Models\PropertyOrganization;
use App\Models\User;
use Illuminate\Support\Facades\DB;

class SubscriptionBillingService
{
    public function assertSandbox(): void
    {
        abort_unless(app()->environment('local', 'testing') && config('marketplace.sandbox_billing'), 409,
            'Development billing is disabled. No live checkout is available.');
    }

    public function prepare(User $user, array $data, string $provider = 'mock'): MarketplacePaymentIntent
    {
        $this->assertSandbox();
        abort_unless(in_array($provider, ['mock', 'marzpay_sandbox'], true), 409, 'Unknown development provider.');
        if ($provider === 'marzpay_sandbox') {
            app(MarzPaySandboxGateway::class)->assertConfigured();
        }

        return DB::transaction(function () use ($user, $data, $provider) {
            $user = User::whereKey($user->id)->lockForUpdate()->firstOrFail();
            abort_if($user->hasLegacyListingRole(), 403, 'Complete account review first.');
            $country = strtoupper($data['country']);
            $organization = isset($data['organization']) ? PropertyOrganization::where('public_id', $data['organization'])->firstOrFail() : null;
            if ($organization) {
                abort_unless((int) $organization->representative_id === (int) $user->id &&
                    app(MarketplaceVerificationService::class)->organizationCanList($organization, $user), 403);
            }
            $request = ['country' => $country, 'plan' => $data['plan'], 'interval' => $data['interval'], 'organization' => $organization?->public_id];
            $existing = MarketplacePaymentIntent::where('user_id', $user->id)->where('idempotency_key', $data['idempotency_key'])->first();
            if ($existing) {
                abort_unless($existing->provider === $provider && $existing->purpose === 'subscription' && ($existing->snapshot['request'] ?? null) === $request, 409, 'Idempotency key already in use.');

                return $existing;
            }
            $market = DB::table('marketplace_countries')->where('code', $country)->where('active', true)->first();
            abort_unless($market, 404);
            abort_unless(app(MarketplaceRollout::class)->enabled(MarketplaceFeature::SubscriptionPurchases, $country), 409, 'Subscription purchases are disabled.');
            $offer = MarketplaceOffer::where('country_code', $country)->where('code', $data['plan'])->where('kind', 'owner_plan')->where('active', true)->firstOrFail();
            $price = $offer->quotedPrice($data['interval'] === 'annual');
            abort_unless($price !== null && $price > 0, 422, 'This billing period has no configured paid price.');
            $history = MarketplaceSubscription::where('country_code', $country)
                ->when($organization, fn ($q) => $q->where('organization_id', $organization->id),
                    fn ($q) => $q->where('user_id', $user->id)->whereNull('organization_id'));
            // No overlapping checkout or stacked future periods. Failed purchases can be retried with a new key.
            abort_if((clone $history)->where('status', 'pending')->exists() ||
                (clone $history)->where('status', 'active')->where('starts_at', '>', now())->exists(), 409, 'A pending or scheduled subscription already exists.');
            $current = (clone $history)->entitled()->orderByDesc('ends_at')->first();
            $start = $current && $current->ends_at->gt(now()) ? $current->ends_at->copy() : now();
            $end = $data['interval'] === 'annual' ? $start->copy()->addYearNoOverflow() : $start->copy()->addMonthNoOverflow();
            $subscription = MarketplaceSubscription::create([
                'user_id' => $user->id, 'organization_id' => $organization?->id, 'country_code' => $country,
                'plan_code' => $offer->code, 'plan_name' => $offer->name, 'currency' => $market->currency,
                'price_minor' => $price, 'billing_interval' => $data['interval'], 'terms' => $offer->terms,
                'status' => 'pending', 'starts_at' => $start, 'ends_at' => $end,
                'grace_ends_at' => $end->copy()->addDays((int) ($offer->terms['grace_days'] ?? 0)),
            ]);

            return MarketplacePaymentIntent::create([
                'user_id' => $user->id, 'subscription_id' => $subscription->id, 'purpose' => 'subscription',
                'provider' => $provider, 'idempotency_key' => $data['idempotency_key'], 'amount_minor' => $price,
                'currency' => $market->currency, 'status' => 'pending',
                'snapshot' => ['request' => $request, 'plan_name' => $offer->name, 'terms' => $offer->terms,
                    'starts_at' => $start->toIso8601String(), 'ends_at' => $end->toIso8601String(), 'sandbox' => true],
            ]);
        }, 3);
    }

    /** Called only inside verified payment reconciliation's transaction. */
    public function applyVerifiedPayment(MarketplacePaymentIntent $payment): void
    {
        if ($payment->purpose !== 'subscription') {
            return;
        }
        $subscription = MarketplaceSubscription::whereKey($payment->subscription_id)->lockForUpdate()->firstOrFail();
        if ($payment->status === 'paid') {
            if ($subscription->status === 'active') {
                return;
            }
            abort_unless($subscription->status === 'pending', 409, 'The subscription checkout is no longer pending.');
            $start = $subscription->starts_at->max(now());
            $end = $subscription->billing_interval === 'annual' ? $start->copy()->addYearNoOverflow() : $start->copy()->addMonthNoOverflow();
            // A verified next period replaces the previous grace period, not its paid period.
            MarketplaceSubscription::whereKeyNot($subscription->id)->where('country_code', $subscription->country_code)
                ->when($subscription->organization_id,
                    fn ($q) => $q->where('organization_id', $subscription->organization_id),
                    fn ($q) => $q->where('user_id', $subscription->user_id)->whereNull('organization_id'))
                ->whereIn('status', ['active', 'trialing'])->where('ends_at', '<=', $start)->where('grace_ends_at', '>', $start)
                ->update(['grace_ends_at' => $start]);
            $subscription->update(['status' => 'active', 'starts_at' => $start, 'ends_at' => $end,
                'grace_ends_at' => $end->copy()->addDays((int) ($subscription->terms['grace_days'] ?? 0))]);
        } elseif (in_array($payment->status, ['failed', 'cancelled'], true) && $subscription->status === 'pending') {
            $subscription->update(['status' => $payment->status]);
        }
        ModerationLog::create(['moderatable_type' => MarketplaceSubscription::class, 'moderatable_id' => $subscription->id,
            'performed_by' => $payment->user_id, 'action' => 'subscription_payment_'.$payment->status,
            'meta' => ['payment' => $payment->public_id, 'provider' => $payment->provider]]);
    }
}
