<?php

namespace App\Http\Controllers\API;

use App\Actions\Auction\PlaceBidAction;
use App\Actions\Auction\ScheduleAuctionAction;
use App\Enums\PropertyStatus;
use App\Http\Controllers\Controller;
use App\Http\Requests\Auction\ListAuctionsRequest;
use App\Http\Requests\Auction\PlaceBidRequest;
use App\Http\Requests\Auction\ScheduleAuctionRequest;
use App\Http\Resources\AuctionResource;
use App\Http\Resources\BidResource;
use App\Models\Auction;
use App\Services\AuctionLifecycle;
use App\Services\MarketplaceVerificationService;
use Carbon\CarbonImmutable;
use Illuminate\Http\Request;

class AuctionController extends Controller
{
    public function index(ListAuctionsRequest $request, AuctionLifecycle $lifecycle)
    {
        $validated = $request->validated();
        $lifecycle->refreshDue();
        $query = Auction::with($this->publicRelations($request))->withCount('bids')
            ->whereHas('property', fn ($query) => $query->approved()->where('is_available', true));
        if ($viewerId = $request->user('sanctum')?->id) {
            $query->withExists(['bids as viewer_has_bid' => fn ($bids) => $bids->where('user_id', $viewerId)]);
        }
        if (! empty($validated['property'])) {
            $query->whereHas('property', fn ($property) => $property->where('public_id', $validated['property']));
        }
        $status = $validated['status'] ?? 'all';
        match ($status) {
            'live' => $query->where('status', 'active')->where('start_time', '<=', now())->where('end_time', '>', now()),
            'upcoming' => $query->where('status', 'scheduled')->where('start_time', '>', now()),
            'ended' => $query->whereIn('status', ['completed', 'unsold', 'ended', 'cancelled']),
            default => $query->whereIn('status', ['scheduled', 'active', 'completed', 'unsold', 'ended', 'cancelled']),
        };
        $auctions = $query->latest('id')->paginate($validated['per_page'] ?? 20)->withQueryString();

        return response()->json($auctions->through(fn (Auction $auction) => (new AuctionResource($auction))->resolve($request)))
            ->header('Cache-Control', 'private, no-store');
    }

    public function store(ScheduleAuctionRequest $request, ScheduleAuctionAction $scheduleAuctionAction)
    {
        $validated = $request->validated();
        $auction = $scheduleAuctionAction(
            $request->user(),
            $validated['property_id'],
            CarbonImmutable::parse($validated['start_time']),
            CarbonImmutable::parse($validated['end_time']),
            (string) $validated['starting_price'],
            isset($validated['reserve_price']) ? (string) $validated['reserve_price'] : null,
        );
        $auction->load(['property.media', 'property.ownershipReview', 'property.propertyOrganization', 'highestBid'])->loadCount('bids');

        return response()->json((new AuctionResource($auction))->resolve($request), 201)->header('Cache-Control', 'private, no-store');
    }

    public function show(Auction $auction, Request $request, AuctionLifecycle $lifecycle, MarketplaceVerificationService $verification)
    {
        abort_unless($auction->property?->status === PropertyStatus::Approved && $auction->property->is_available, 404);
        $auction = $lifecycle->refresh($auction);
        $auction->load([...$this->publicRelations($request), 'bids' => fn ($query) => $query->latest('id')->limit(50)])->loadCount('bids');
        if ($viewer = $request->user('sanctum')) {
            $auction->loadExists(['bids as viewer_has_bid' => fn ($bids) => $bids->where('user_id', $viewer->id)]);
            $auction->setAttribute('viewer_identity_verified', $verification->identityApproval($viewer) !== null);
        }

        return response()->json((new AuctionResource($auction))->resolve($request))->header('Cache-Control', 'private, no-store');
    }

    public function placeBid(PlaceBidRequest $request, Auction $auction, PlaceBidAction $placeBidAction)
    {
        $validated = $request->validated();
        $bid = $placeBidAction($request->user(), $auction, (string) $validated['amount'], $request->ip(), $request->userAgent());

        return response()->json((new BidResource($bid))->resolve($request), 201);
    }

    private function publicRelations(Request $request): array
    {
        return ['property' => function ($query) use ($request) {
            $query->with(['media', 'ownershipReview', 'propertyOrganization']);
            if ($userId = $request->user('sanctum')?->id) {
                $query->withExists(['favoritedBy as is_favorited' => fn ($favorites) => $favorites->where('user_id', $userId)]);
            }
        }, 'highestBid'];
    }
}
