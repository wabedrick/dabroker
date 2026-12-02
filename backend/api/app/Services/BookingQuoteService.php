<?php

namespace App\Services;

use App\Enums\MarketplaceFeature;
use App\Models\Lodging;
use App\Models\LodgingRoom;
use App\Models\MarketplaceOffer;
use Illuminate\Support\Facades\DB;

class BookingQuoteService
{
    public function __construct(private readonly MarketplaceRollout $rollout) {}

    public function quote(Lodging $lodging, ?LodgingRoom $room, int $nights, int $rooms): array
    {
        $currency = strtoupper($room?->currency ?? $lodging->currency);
        $total = bcmul(bcmul((string) ($room?->price ?? $lodging->price_per_night), (string) $nights, 2), (string) $rooms, 2);
        $basisPoints = $this->commissionRate($lodging, $currency);
        $commissionUnrounded = bcdiv(bcmul($total, (string) $basisPoints, 2), '10000', 4);

        return [
            'total_price' => $total,
            'price_currency' => $currency,
            'commission_basis_points' => $basisPoints,
            'commission_amount' => bcadd($commissionUnrounded, '0.005', 2),
        ];
    }

    private function commissionRate(Lodging $lodging, string $currency): int
    {
        $country = DB::table('marketplace_countries')->where('active', true)
            ->where(fn ($query) => $query->where('code', strtoupper($lodging->country))->orWhere('name', $lodging->country))
            ->where('currency', $currency)->value('code');
        $code = match ($lodging->type) {
            'guest_house', 'guesthouse' => 'budget-guest-house',
            'hotel', 'lodge' => 'hotel-lodge',
            'apartment', 'furnished_apartment' => 'furnished-apartment',
            default => null,
        };
        if (! $country || ! $code || ! $this->rollout->enabled(MarketplaceFeature::AccommodationCommissions, $country)) {
            return 0;
        }

        $offer = MarketplaceOffer::where('country_code', $country)->where('code', $code)
            ->where('kind', 'booking_commission')->where('active', true)->first();

        return (int) ($offer?->terms['rate_basis_points'] ?? 0);
    }
}
