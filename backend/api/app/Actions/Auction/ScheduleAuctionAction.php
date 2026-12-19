<?php

namespace App\Actions\Auction;

use App\Enums\PropertyStatus;
use App\Models\Auction;
use App\Models\Property;
use App\Models\User;
use App\Services\AuctionLifecycle;
use App\Services\MarketplaceVerificationService;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

/** The owner of an approved, available property schedules its auction. */
class ScheduleAuctionAction
{
    public function __construct(
        private readonly MarketplaceVerificationService $verification,
        private readonly AuctionLifecycle $lifecycle,
    ) {}

    public function __invoke(
        User $seller,
        string $propertyPublicId,
        CarbonImmutable $startsAt,
        CarbonImmutable $endsAt,
        string $startingPrice,
        ?string $reservePrice,
    ): Auction {
        return DB::transaction(function () use ($seller, $propertyPublicId, $startsAt, $endsAt, $startingPrice, $reservePrice): Auction {
            $property = Property::where('public_id', $propertyPublicId)->lockForUpdate()->firstOrFail();
            $this->guard($seller, $property);

            $auction = Auction::create([
                'property_id' => $property->id, 'seller_id' => $seller->id,
                'start_time' => $startsAt->utc(), 'end_time' => $endsAt->utc(),
                'starting_price' => $startingPrice, 'reserve_price' => $reservePrice,
                'status' => 'scheduled',
            ]);

            return $this->lifecycle->refresh($auction);
        }, 3);
    }

    private function guard(User $seller, Property $property): void
    {
        abort_unless($property->owner_id === $seller->id, 403, 'Only the property owner can schedule its auction.');
        if ($property->property_organization_id) {
            abort_unless($this->verification->organizationCanList($property->propertyOrganization, $seller), 403);
        }
        abort_unless($property->status === PropertyStatus::Approved && $property->is_available, 409, 'Only approved, available properties can be auctioned.');
        $this->verification->assertCanPublish($property);
        abort_if($property->auctions()->whereIn('status', ['scheduled', 'active'])->where('end_time', '>', now())->exists(),
            409, 'This property already has an upcoming or live auction.');
    }
}
