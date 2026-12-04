<?php

namespace App\Services;

use App\Enums\MarketplaceFeature;
use App\Models\ListingPromotion;
use App\Models\MarketplaceOffer;
use App\Models\MarketplacePaymentIntent;
use App\Models\ModerationLog;
use App\Models\Property;
use App\Models\User;
use Carbon\Carbon;
use Illuminate\Support\Facades\DB;

class PromotionBillingService
{
    public function prepare(User $user, Property $property, array $data): MarketplacePaymentIntent
    {
        app(SubscriptionBillingService::class)->assertSandbox();
        return DB::transaction(function () use ($user, $property, $data) {
            $property = Property::whereKey($property->id)->lockForUpdate()->firstOrFail();
            $user = User::whereKey($user->id)->lockForUpdate()->firstOrFail();
            abort_unless((int) $property->owner_id === (int) $user->id, 403);
            $start = isset($data['starts_at']) ? Carbon::parse($data['starts_at'])->utc()->toIso8601String() : null;
            $request = ['property' => $property->public_id, 'package' => $data['package'], 'starts_at' => $start];
            $existing = MarketplacePaymentIntent::where('user_id', $user->id)->where('idempotency_key', $data['idempotency_key'])->first();
            if ($existing) {
                abort_unless($existing->purpose === 'promotion' && ($existing->snapshot['request'] ?? null) === $request, 409, 'Idempotency key already in use.');
                return $existing;
            }
            abort_if(ListingPromotion::where('user_id', $user->id)->where('idempotency_key', $data['idempotency_key'])->exists(), 409, 'Idempotency key already used for an included boost.');
            abort_unless(app(ListingPromotionService::class)->eligible($property), 409, 'The property is not eligible for promotion.');
            $market = DB::table('marketplace_countries')->where('active', true)->where(fn ($q) => $q->where('code', strtoupper($property->country))->orWhere('name', $property->country))->first();
            abort_unless($market && app(MarketplaceRollout::class)->enabled(MarketplaceFeature::PaidPropertyPromotions, $market->code), 409, 'Promotions are not enabled.');
            $offer = MarketplaceOffer::where('country_code', $market->code)->where('code', $data['package'])->where('kind', 'property_promotion')->where('active', true)->firstOrFail();
            abort_unless($offer->price_minor > 0, 422, 'A paid package price is required.');
            $starts = $start ? Carbon::parse($start) : now();
            abort_if($starts->lt(now()->subSeconds(5)) || $starts->gt(now()->addDays(90)), 422, 'Choose a start within the next 90 days.');
            $ends = $starts->copy()->addDays((int) $offer->terms['duration_days']);
            abort_if(ListingPromotion::funded()->where('property_id', $property->id)->where('starts_at', '<', $ends)->where('ends_at', '>', $starts)->exists(), 409, 'A promotion already covers these dates.');
            abort_if(MarketplacePaymentIntent::where('promotion_property_id', $property->id)->where('status', 'pending')->exists(), 409, 'A promotion checkout is already pending.');
            return MarketplacePaymentIntent::create([
                'user_id' => $user->id, 'promotion_property_id' => $property->id, 'purpose' => 'promotion', 'provider' => 'mock',
                'idempotency_key' => $data['idempotency_key'], 'amount_minor' => $offer->price_minor, 'currency' => $market->currency, 'status' => 'pending',
                'snapshot' => ['request' => $request, 'country_code' => $market->code, 'package_name' => $offer->name, 'terms' => $offer->terms,
                    'starts_at' => $starts->toIso8601String(), 'ends_at' => $ends->toIso8601String(), 'sandbox' => true],
            ]);
        }, 3);
    }

    public function applyVerifiedPayment(MarketplacePaymentIntent $payment): void
    {
        if ($payment->purpose !== 'promotion' || $payment->status !== 'paid') return;
        if (ListingPromotion::where('payment_id', $payment->id)->exists()) return;
        $property = Property::whereKey($payment->promotion_property_id)->lockForUpdate()->firstOrFail();
        abort_unless((int) $property->owner_id === (int) $payment->user_id, 409, 'Listing management changed during checkout.');
        $starts = Carbon::parse($payment->snapshot['starts_at'])->max(now());
        $ends = $starts->copy()->addDays((int) $payment->snapshot['terms']['duration_days']);
        abort_if(ListingPromotion::funded()->where('property_id', $property->id)->where('starts_at', '<', $ends)->where('ends_at', '>', $starts)->exists(), 409, 'Another promotion already covers this period.');
        $promotion = ListingPromotion::create([
            'user_id' => $payment->user_id, 'property_id' => $property->id, 'payment_id' => $payment->id,
            'idempotency_key' => $payment->idempotency_key, 'country_code' => $payment->snapshot['country_code'],
            'package_code' => $payment->snapshot['request']['package'], 'placement' => $payment->snapshot['terms']['placement'],
            'terms' => $payment->snapshot['terms'], 'starts_at' => $starts, 'ends_at' => $ends, 'allowance_month' => $starts->copy()->startOfMonth(),
        ]);
        ModerationLog::create(['moderatable_type' => ListingPromotion::class, 'moderatable_id' => $promotion->id,
            'performed_by' => $payment->user_id, 'action' => 'promotion_payment_verified', 'meta' => ['payment' => $payment->public_id]]);
    }
}
