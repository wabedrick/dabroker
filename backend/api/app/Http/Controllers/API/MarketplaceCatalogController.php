<?php

namespace App\Http\Controllers\API;

use App\Actions\Marketplace\SaveMarketplaceCountryAction;
use App\Actions\Marketplace\SaveMarketplaceOfferAction;
use App\Http\Controllers\Controller;
use App\Models\MarketplaceOffer;
use App\Services\MarketplaceRollout;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class MarketplaceCatalogController extends Controller
{
    public function countries()
    {
        return response()->json(['data' => DB::table('marketplace_countries')
            ->where('active', true)->orderBy('name')->get(['code', 'name'])]);
    }

    public function show(string $country, MarketplaceRollout $rollout)
    {
        $market = DB::table('marketplace_countries')->where('code', strtoupper($country))->where('active', true)
            ->first(['code', 'name', 'currency', 'currency_symbol', 'currency_decimals']);
        abort_unless($market, 404);

        $offers = MarketplaceOffer::query()->where('country_code', $market->code)->where('active', true)
            ->whereIn('kind', ['owner_plan', 'property_promotion', 'professional_plan'])->orderBy('price_minor')->get();

        return response()->json(['data' => ['country' => $market, 'offers' => $offers, 'configured_features' => $rollout->forCountry($market->code), 'checkout_available' => false,
            'sandbox_checkout_available' => app()->environment('local', 'testing') && (bool) config('marketplace.sandbox_billing')]]);
    }

    public function adminIndex()
    {
        return response()->json([
            'countries' => DB::table('marketplace_countries')->select([
                'code', 'name', 'currency', 'currency_symbol', 'currency_decimals', 'active',
            ])->orderBy('name')->get(),
            'offers' => MarketplaceOffer::orderBy('country_code')->orderBy('kind')->orderBy('price_minor')->get(),
            'evidence_requirements' => \App\Models\MarketplaceEvidenceRequirement::orderBy('country_code')->orderBy('kind')->orderBy('listing_type')->get(),
        ])->header('Cache-Control', 'private, no-store');
    }

    public function updateOffer(Request $request, string $country, string $code, SaveMarketplaceOfferAction $save)
    {
        $data = $request->validate([
            'kind' => 'required|in:owner_plan,property_promotion,booking_commission,professional_plan',
            'name' => 'required|string|max:120',
            'description' => 'nullable|string|max:1500',
            'price_minor' => 'required|integer|min:0|max:1000000000000',
            'annual_price_minor' => 'nullable|integer|min:0|max:1000000000000',
            'terms' => 'required|array',
            'terms.active_listings' => 'required_if:kind,owner_plan|integer|min:0|max:100000',
            'terms.monthly_boosts' => 'sometimes|integer|min:0|max:100000',
            'terms.staff_accounts' => 'sometimes|integer|min:0|max:100000',
            'terms.features' => 'sometimes|array|max:30',
            'terms.features.*' => 'string|max:80',
            'terms.trial_days' => 'sometimes|integer|min:0|max:365',
            'terms.grace_days' => 'sometimes|integer|min:0|max:365',
            'terms.discount_basis_points' => 'sometimes|integer|min:0|max:9900',
            'terms.discount_starts_at' => 'nullable|required_with:terms.discount_ends_at|date',
            'terms.discount_ends_at' => 'nullable|required_with:terms.discount_starts_at|date|after:terms.discount_starts_at',
            'terms.duration_days' => 'required_if:kind,property_promotion|integer|min:1|max:365',
            'terms.placement' => 'required_if:kind,property_promotion|in:search,featured,homepage',
            'terms.rate_basis_points' => 'required_if:kind,booking_commission|integer|min:0|max:10000',
            'active' => 'required|boolean',
        ]);

        return response()->json(['data' => $save($request->user(), $country, $code, $data)]);
    }

    public function updateCountry(Request $request, string $country, SaveMarketplaceCountryAction $save)
    {
        $data = $request->validate([
            'name' => 'required|string|max:120', 'currency' => 'required|regex:/^[A-Z]{3}$/',
            'currency_symbol' => 'required|string|max:12', 'currency_decimals' => 'required|integer|min:0|max:4',
            'active' => 'required|boolean',
        ]);
        $save($country, $data);

        return response()->noContent();
    }
}
