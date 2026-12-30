<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Http\Requests\Promotion\ListPromotionsRequest;
use App\Http\Requests\Promotion\StorePromotionRequest;
use App\Models\ListingPromotion;
use App\Models\Property;
use App\Services\ListingPromotionService;
use App\Services\MarketplaceRollout;
use App\Services\MarketplaceVerificationService;
use Illuminate\Http\Request;

class ListingPromotionController extends Controller
{
    public function __construct(
        private ListingPromotionService $promotions,
        private MarketplaceVerificationService $verification,
        private MarketplaceRollout $rollout,
    ) {}

    public function catalog(Request $request, Property $property)
    {
        abort_unless((int) $property->owner_id === (int) $request->user()->id, 403);
        if ($property->property_organization_id) {
            abort_unless($this->verification->organizationCanList($property->propertyOrganization, $request->user()), 403);
        }
        $market = \Illuminate\Support\Facades\DB::table('marketplace_countries')->where('active', true)
            ->where(fn ($q) => $q->where('code', strtoupper($property->country))->orWhere('name', $property->country))
            ->first(['code', 'currency', 'currency_symbol', 'currency_decimals']);
        abort_unless($market, 404);
        return response()->json(['data' => ['country' => $market,
            'property' => $property->only(['public_id', 'title', 'status', 'is_available']),
            'included_boost' => $this->promotions->allowance($request->user(), $property, $market->code),
            'offers' => ! config('marketplace.digital_purchases_enabled') ? [] : \App\Models\MarketplaceOffer::where('country_code', $market->code)->where('kind', 'property_promotion')->where('active', true)->orderBy('price_minor')->get(),
            'sandbox_checkout_available' => app()->environment('local', 'testing') && config('marketplace.sandbox_billing') &&
                $this->rollout->enabled(\App\Enums\MarketplaceFeature::PaidPropertyPromotions, $market->code),
        ]])->header('Cache-Control', 'private, no-store');
    }

    public function index(ListPromotionsRequest $request)
    {
        $items = ListingPromotion::where('user_id', $request->user()->id)->with(['property', 'payment:id,status', 'subscription:id,status'])
            ->when($request->filled('property'), fn ($q) => $q->whereHas('property', fn ($p) => $p->where('public_id', $request->input('property'))))
            ->latest('id')->paginate(20)->through(fn ($promotion) => [
                ...$promotion->attributesToArray(),
                'property' => $promotion->property?->only(['public_id', 'title']),
                'state' => $promotion->payment?->status === 'refunded' || $promotion->subscription?->status === 'refunded' ? 'refunded'
                    : ($promotion->ends_at->lte(now()) ? 'expired'
                        : (! $promotion->property || ! $this->promotions->eligible($promotion->property) ? 'unavailable'
                            : ($promotion->starts_at->gt(now()) ? 'scheduled' : 'active'))),
            ]);
        return response()->json($items)->header('Cache-Control', 'private, no-store');
    }

    public function store(StorePromotionRequest $request, Property $property, ListingPromotionService $service)
    {
        $data = $request->validated();
        $promotion = $service->includedBoost($request->user(), $property, $data['idempotency_key'], $data['starts_at'] ?? null);
        return response()->json(['data' => $promotion], $promotion->wasRecentlyCreated ? 201 : 200);
    }
}
