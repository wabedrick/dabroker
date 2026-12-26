<?php

namespace App\Http\Controllers\API;

use App\Actions\Lodging\SetLodgingAvailabilityAction;
use App\Http\Controllers\Controller;
use App\Http\Requests\Lodging\SetLodgingAvailabilityRequest;
use App\Models\Lodging;
use App\Rules\MaxDateRange;
use Carbon\CarbonPeriod;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;

class HostLodgingAvailabilityController extends Controller
{
    public function index(Lodging $lodging, Request $request)
    {
        if ($lodging->host_id !== Auth::id()) {
            abort(403, 'Unauthorized');
        }

        $startDate = $request->input('start_date') ?? now()->format('Y-m-d');
        $endDate = $request->input('end_date') ?? now()->addMonths(3)->format('Y-m-d');
        validator(['start_date' => $startDate, 'end_date' => $endDate], [
            'start_date' => ['bail', 'string', 'date'],
            'end_date' => ['bail', 'string', 'date', 'after_or_equal:start_date', new MaxDateRange($startDate)],
        ])->validate();

        $availability = $lodging->availability()
            ->whereBetween('date', [$startDate, $endDate])
            ->get()
            ->keyBy('date');

        // Fill in missing dates with default availability
        $period = CarbonPeriod::create($startDate, $endDate);
        $result = [];

        foreach ($period as $date) {
            $dateStr = $date->format('Y-m-d');
            if (isset($availability[$dateStr])) {
                $result[] = $availability[$dateStr];
            } else {
                $result[] = [
                    'date' => $dateStr,
                    'is_available' => true,
                    'price_override' => null,
                ];
            }
        }

        return response()->json(['data' => $result]);
    }

    public function update(SetLodgingAvailabilityRequest $request, Lodging $lodging, SetLodgingAvailabilityAction $setAvailability)
    {
        $validated = $request->validated();

        $setAvailability($lodging, $validated['start_date'], $validated['end_date'],
            (bool) $validated['is_available'], $validated['price_override'] ?? null);

        return response()->json(['message' => 'Availability updated successfully']);
    }
}
