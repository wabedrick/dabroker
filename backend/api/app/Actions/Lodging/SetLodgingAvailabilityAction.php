<?php

namespace App\Actions\Lodging;

use App\Models\Lodging;
use App\Models\LodgingAvailability;
use Carbon\CarbonPeriod;
use Illuminate\Support\Facades\DB;

/** Sets whether each night in a date range can be booked, and its price. */
final class SetLodgingAvailabilityAction
{
    public function __invoke(Lodging $lodging, string $startDate, string $endDate, bool $isAvailable, int|float|string|null $priceOverride): void
    {
        $period = CarbonPeriod::create($startDate, $endDate);

        DB::transaction(function () use ($lodging, $period, $isAvailable, $priceOverride): void {
            Lodging::query()->lockForUpdate()->findOrFail($lodging->id);
            foreach ($period as $date) {
                LodgingAvailability::updateOrCreate(
                    ['lodging_id' => $lodging->id, 'date' => $date->format('Y-m-d')],
                    ['is_available' => $isAvailable, 'price_override' => $priceOverride],
                );
            }
        }, 3);
    }
}
