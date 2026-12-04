<?php

namespace App\Http\Controllers;

use App\Enums\PropertyStatus;
use App\Http\Resources\AuctionResource;
use App\Http\Resources\BidResource;
use App\Models\Auction;
use App\Models\Bid;
use App\Models\Property;
use App\Services\MarketplaceVerificationService;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;

use App\Events\BidPlaced;

use Illuminate\Support\Str;

class AuctionController extends Controller
{
    public function index(Request $request)
    {
        $auctions = Auction::with(['property.media', 'highestBid'])->withCount('bids')
            ->whereHas('property', fn ($query) => $query->approved()->where('is_available', true))
            ->where('status', 'active')
            ->where('end_time', '>', now())
            ->latest()
            ->paginate(20);

        return response()->json($auctions->through(fn (Auction $auction) => (new AuctionResource($auction))->resolve($request)));
    }

    public function store(Request $request, MarketplaceVerificationService $verification)
    {
        $validated = $request->validate([
            'property_id' => 'required|exists:properties,public_id',
            'start_time' => 'required|date|after:now',
            'end_time' => 'required|date|after:start_time',
            'starting_price' => 'required|numeric|min:0',
            'reserve_price' => 'nullable|numeric|min:0',
        ]);

        $property = Property::where('public_id', $validated['property_id'])->firstOrFail();

        if ($property->owner_id !== Auth::id()) {
            return response()->json(['message' => 'Unauthorized'], 403);
        }

        if ($property->property_organization_id) {
            abort_unless($verification->organizationCanList($property->propertyOrganization, $request->user()), 403);
        }
        abort_unless($property->status === PropertyStatus::Approved && $property->is_available, 409, 'Only approved, available properties can be auctioned.');
        $verification->assertCanPublish($property);

        $auction = Auction::create([
            'public_id' => (string) Str::uuid(),
            'property_id' => $property->id,
            'seller_id' => Auth::id(),
            'start_time' => $validated['start_time'],
            'end_time' => $validated['end_time'],
            'starting_price' => $validated['starting_price'],
            'reserve_price' => $validated['reserve_price'] ?? null,
            'status' => 'scheduled',
        ]);

        return response()->json((new AuctionResource($auction))->resolve($request), 201);
    }

    public function show(Auction $auction, Request $request)
    {
        abort_unless($auction->property?->status === PropertyStatus::Approved && $auction->property->is_available, 404);
        $auction->load(['property.media', 'highestBid', 'bids' => fn ($query) => $query->latest('id')->limit(50)])->loadCount('bids');

        return response()->json((new AuctionResource($auction))->resolve($request));
    }

    public function placeBid(Request $request, Auction $auction)
    {
        if ($auction->seller_id === Auth::id()) {
            return response()->json(['message' => 'Sellers cannot bid on their own auctions.'], 422);
        }

        $validated = $request->validate([
            'amount' => 'required|numeric',
        ]);

        $amount = $validated['amount'];

        return DB::transaction(function () use ($auction, $amount, $request) {
            /** @var Auction $lockedAuction */
            $lockedAuction = Auction::where('id', $auction->id)->lockForUpdate()->firstOrFail();

            abort_unless($lockedAuction->property?->status === PropertyStatus::Approved && $lockedAuction->property->is_available, 404);

            if ($lockedAuction->status !== 'active' || $lockedAuction->end_time <= now() || $lockedAuction->start_time > now()) {
                return response()->json(['message' => 'Auction is not active'], 400);
            }

            $minBid = $lockedAuction->current_price ? $lockedAuction->current_price : $lockedAuction->starting_price;

            if ($amount <= $minBid) {
                return response()->json(['message' => 'Bid must be higher than current price'], 400);
            }

            $bid = Bid::create([
                'public_id' => (string) Str::uuid(),
                'auction_id' => $lockedAuction->id,
                'user_id' => Auth::id(),
                'amount' => $amount,
                'ip_address' => $request->ip(),
                'user_agent' => $request->userAgent(),
            ]);

            $lockedAuction->update(['current_price' => $amount]);

            $bid->load('auction');
            broadcast(new BidPlaced($bid))->toOthers();

            return response()->json((new BidResource($bid))->resolve($request), 201);
        });
    }
}
