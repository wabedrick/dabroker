<?php

namespace App\Http\Controllers;

use App\Enums\PropertyStatus;
use App\Events\BidPlaced;
use App\Http\Resources\AuctionResource;
use App\Http\Resources\BidResource;
use App\Models\Auction;
use App\Models\Bid;
use App\Models\Property;
use App\Models\User;
use App\Notifications\AccountNotification;
use App\Services\MarketplaceVerificationService;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

class AuctionController extends Controller
{
    public function index(Request $request)
    {
        $validated = $request->validate([
            'status' => 'nullable|in:all,live,upcoming,ended',
            'property' => 'nullable|uuid',
            'page' => 'sometimes|integer|min:1',
            'per_page' => 'sometimes|integer|min:1|max:50',
        ]);
        app(\App\Services\AuctionLifecycle::class)->refreshDue();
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

    public function store(Request $request, MarketplaceVerificationService $verification)
    {
        $validated = $request->validate([
            'property_id' => 'required|exists:properties,public_id',
            'start_time' => 'required|date|after:now',
            'end_time' => 'required|date|after:start_time',
            'starting_price' => 'required|numeric|min:0|max:9999999999999.99|decimal:0,2',
            'reserve_price' => 'nullable|numeric|gte:starting_price|max:9999999999999.99|decimal:0,2',
        ]);

        return DB::transaction(function () use ($validated, $request, $verification) {
            $property = Property::where('public_id', $validated['property_id'])->lockForUpdate()->firstOrFail();
            abort_unless($property->owner_id === Auth::id(), 403, 'Only the property owner can schedule its auction.');
            if ($property->property_organization_id) {
                abort_unless($verification->organizationCanList($property->propertyOrganization, $request->user()), 403);
            }
            abort_unless($property->status === PropertyStatus::Approved && $property->is_available, 409, 'Only approved, available properties can be auctioned.');
            $verification->assertCanPublish($property);
            abort_if($property->auctions()->whereIn('status', ['scheduled', 'active'])->where('end_time', '>', now())->exists(),
                409, 'This property already has an upcoming or live auction.');
            $auction = Auction::create([
                'property_id' => $property->id, 'seller_id' => Auth::id(),
                'start_time' => \Carbon\CarbonImmutable::parse($validated['start_time'])->utc(),
                'end_time' => \Carbon\CarbonImmutable::parse($validated['end_time'])->utc(),
                'starting_price' => $validated['starting_price'], 'reserve_price' => $validated['reserve_price'] ?? null,
                'status' => 'scheduled',
            ]);
            $auction = app(\App\Services\AuctionLifecycle::class)->refresh($auction);
            $auction->load(['property.media', 'property.ownershipReview', 'property.propertyOrganization', 'highestBid'])->loadCount('bids');

            return response()->json((new AuctionResource($auction))->resolve($request), 201)->header('Cache-Control', 'private, no-store');
        }, 3);
    }

    public function show(Auction $auction, Request $request)
    {
        abort_unless($auction->property?->status === PropertyStatus::Approved && $auction->property->is_available, 404);
        $auction = app(\App\Services\AuctionLifecycle::class)->refresh($auction);
        $auction->load([...$this->publicRelations($request), 'bids' => fn ($query) => $query->latest('id')->limit(50)])->loadCount('bids');
        if ($viewerId = $request->user('sanctum')?->id) {
            $auction->loadExists(['bids as viewer_has_bid' => fn ($bids) => $bids->where('user_id', $viewerId)]);
        }

        return response()->json((new AuctionResource($auction))->resolve($request))->header('Cache-Control', 'private, no-store');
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

    public function placeBid(Request $request, Auction $auction)
    {
        if ($auction->seller_id === Auth::id()) {
            return response()->json(['message' => 'Sellers cannot bid on their own auctions.'], 422);
        }

        $validated = $request->validate([
            'amount' => 'required|numeric|min:0|max:9999999999999.99|decimal:0,2',
        ]);

        $amount = $validated['amount'];

        return DB::transaction(function () use ($auction, $amount, $request) {
            /** @var Auction $lockedAuction */
            $lockedAuction = Auction::where('id', $auction->id)->lockForUpdate()->firstOrFail();

            $lockedAuction->setRelation('property', $lockedAuction->property()->lockForUpdate()->first());
            abort_unless($lockedAuction->property?->status === PropertyStatus::Approved && $lockedAuction->property->is_available, 404);

            $lockedAuction = app(\App\Services\AuctionLifecycle::class)->refresh($lockedAuction);
            if ($lockedAuction->status !== 'active' || $lockedAuction->end_time <= now() || $lockedAuction->start_time > now()) {
                return response()->json(['message' => 'Auction is not active'], 400);
            }

            $minBid = $lockedAuction->minimumNextBid();

            if (bccomp((string) $amount, $minBid, 2) < 0) {
                return response()->json(['message' => 'The bid is too low. Refresh the auction for the current minimum.', 'minimum_next_bid' => $minBid], 422);
            }

            $previousLeader = $lockedAuction->bids()->orderByDesc('amount')->orderBy('id')->value('user_id');
            $bid = Bid::create([
                'public_id' => (string) Str::uuid(),
                'auction_id' => $lockedAuction->id,
                'user_id' => Auth::id(),
                'amount' => $amount,
                'ip_address' => $request->ip(),
                'user_agent' => $request->userAgent(),
            ]);

            $lockedAuction->update(['current_price' => $amount]);
            $this->notifyBid($lockedAuction, $amount, $previousLeader);

            $bid->load('auction');
            app(\App\Services\AuctionLifecycle::class)->broadcast(new BidPlaced($bid), toOthers: true);

            return response()->json((new BidResource($bid))->resolve($request), 201);
        }, 3);
    }

    /** Tells the seller about a new bid and the previous leader that they were outbid. */
    private function notifyBid(Auction $auction, string $amount, ?int $previousLeader): void
    {
        $title = $auction->property?->title ?? 'your auction';
        $price = strtoupper($auction->property?->currency ?? 'UGX').' '.number_format((float) $amount, 2);
        $target = AccountNotification::target('auction', $auction->public_id);
        AccountNotification::send(User::find($auction->seller_id), new AccountNotification(
            'auction.bid_received', 'New bid', "A bid of {$price} was placed on {$title}.", $target,
        ));
        if ($previousLeader !== null && $previousLeader !== Auth::id()) {
            AccountNotification::send(User::find($previousLeader), new AccountNotification(
                'auction.outbid', 'You have been outbid', "Someone bid {$price} on {$title}. Bid again to stay in the lead.", $target,
            ));
        }
    }
}
