<?php

namespace App\Http\Controllers\API;

use App\Actions\Subscription\SelectSubscriptionListingsAction;
use App\Http\Controllers\Controller;
use App\Http\Requests\Subscription\ListSubscriptionsRequest;
use App\Http\Requests\Subscription\SelectSubscriptionListingsRequest;
use App\Http\Requests\Subscription\StartTrialRequest;
use App\Http\Requests\Subscription\SubscriptionMarketRequest;
use App\Models\MarketplaceSubscription;
use App\Services\MarketplaceSubscriptionService;
use Illuminate\Http\Request;

class MarketplaceSubscriptionController extends Controller
{
    public function overview(SubscriptionMarketRequest $request, \App\Services\OwnerSubscriptionOverview $overview)
    {
        $data = $request->validated();

        return response()->json(['data' => $overview->forOwner($request->user(), strtoupper($data['country']), $this->organization($request))])
            ->header('Cache-Control', 'private, no-store');
    }

    public function listingOptions(SubscriptionMarketRequest $request, \App\Services\MarketplaceEntitlements $entitlements)
    {
        $data = $request->validated();
        $organization = $this->organization($request);
        $market = \Illuminate\Support\Facades\DB::table('marketplace_countries')->where('code', strtoupper($data['country']))->where('active', true)->first();
        abort_unless($market, 404);
        $properties = \App\Models\Property::subscribableInMarket($market, $organization, $request->user()->id)
            ->orderBy('id')->get(['public_id', 'title', 'is_available']);

        return response()->json(['data' => ['limit' => $entitlements->listingLimit($market->code, $organization?->id, $request->user()->id),
            'properties' => $properties->map(fn ($p) => ['id' => $p->public_id, 'title' => $p->title, 'is_available' => $p->is_available])]])
            ->header('Cache-Control', 'private, no-store');
    }

    public function selectListings(SelectSubscriptionListingsRequest $request, SelectSubscriptionListingsAction $select)
    {
        $data = $request->validated();
        $select($request->user(), $this->organization($request), $data['country'], $data['properties']);

        return response()->noContent();
    }

    public function index(ListSubscriptionsRequest $request)
    {
        $organization = $this->organization($request);

        return response()->json(MarketplaceSubscription::where('user_id', $request->user()->id)
            ->withExists(['payment as awaiting_marzpay_confirmation' => fn ($q) => $q->where('provider', 'marzpay_sandbox')->where('status', 'pending')])
            ->when($request->filled('country'), fn ($q) => $q->where('country_code', strtoupper($request->input('country'))))
            ->when($organization, fn ($q) => $q->where('organization_id', $organization->id),
                fn ($q) => $q->when($request->filled('country'), fn ($personal) => $personal->whereNull('organization_id')))
            ->with('organization:id,public_id,legal_name')->latest('id')->paginate(20)
            ->through(fn ($subscription) => [...$subscription->makeHidden('awaiting_marzpay_confirmation')->toArray(),
                'can_cancel' => ! $subscription->awaiting_marzpay_confirmation,
                'organization' => $subscription->organization?->only(['public_id', 'legal_name'])]))
            ->header('Cache-Control', 'private, no-store');
    }

    public function trial(StartTrialRequest $request, MarketplaceSubscriptionService $service)
    {
        $data = $request->validated();

        return response()->json(['data' => $service->startTrial($request->user(), strtoupper($data['country']), $data['plan'])], 201);
    }

    public function cancel(Request $request, MarketplaceSubscription $subscription, MarketplaceSubscriptionService $service)
    {
        return response()->json(['data' => $service->cancel($request->user(), $subscription)]);
    }

    private function organization(Request $request): ?\App\Models\PropertyOrganization
    {
        if (! $request->filled('organization')) {
            return null;
        }
        $organization = \App\Models\PropertyOrganization::where('public_id', $request->input('organization'))->firstOrFail();
        abort_unless((int) $organization->representative_id === (int) $request->user()->id, 403);

        return $organization;
    }
}
