<?php

namespace App\Http\Controllers\API;

use App\Actions\Subscription\SelectSubscriptionListingsAction;
use App\Http\Controllers\Controller;
use App\Models\MarketplaceSubscription;
use App\Services\MarketplaceSubscriptionService;
use Illuminate\Http\Request;

class MarketplaceSubscriptionController extends Controller
{
    public function overview(Request $request, \App\Services\OwnerSubscriptionOverview $overview)
    {
        $data = $request->validate(['country' => 'required|string|size:2', 'organization' => 'nullable|uuid']);

        return response()->json(['data' => $overview->forOwner($request->user(), strtoupper($data['country']), $this->organization($request))])
            ->header('Cache-Control', 'private, no-store');
    }

    public function listingOptions(Request $request, \App\Services\MarketplaceEntitlements $entitlements)
    {
        $data = $request->validate(['country' => 'required|string|size:2', 'organization' => 'nullable|uuid']);
        $organization = $this->organization($request);
        $market = \Illuminate\Support\Facades\DB::table('marketplace_countries')->where('code', strtoupper($data['country']))->where('active', true)->first();
        abort_unless($market, 404);
        $properties = \App\Models\Property::subscribableInMarket($market, $organization, $request->user()->id)
            ->orderBy('id')->get(['public_id', 'title', 'is_available']);

        return response()->json(['data' => ['limit' => $entitlements->listingLimit($market->code, $organization?->id, $request->user()->id),
            'properties' => $properties->map(fn ($p) => ['id' => $p->public_id, 'title' => $p->title, 'is_available' => $p->is_available])]])
            ->header('Cache-Control', 'private, no-store');
    }

    public function selectListings(Request $request, SelectSubscriptionListingsAction $select)
    {
        $data = $request->validate(['country' => 'required|string|size:2', 'organization' => 'nullable|uuid', 'properties' => 'present|array|max:1000', 'properties.*' => 'required|uuid|distinct']);
        $select($request->user(), $this->organization($request), $data['country'], $data['properties']);

        return response()->noContent();
    }

    public function index(Request $request)
    {
        $request->validate(['country' => 'sometimes|string|size:2', 'organization' => 'nullable|uuid']);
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

    public function trial(Request $request, MarketplaceSubscriptionService $service)
    {
        $data = $request->validate(['country' => 'required|string|size:2', 'plan' => 'required|string|max:50']);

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
