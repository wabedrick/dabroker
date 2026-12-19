<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Http\Requests\Lodging\StoreLodgingRoomRequest;
use App\Http\Requests\Lodging\UpdateLodgingRoomRequest;
use App\Http\Resources\LodgingRoomResource;
use App\Models\Lodging;
use App\Models\LodgingRoom;
use Illuminate\Support\Facades\Auth;

class HostLodgingRoomController extends Controller
{
    public function index(Lodging $lodging)
    {
        if ($lodging->host_id !== Auth::id()) {
            abort(403, 'Unauthorized');
        }

        $rooms = $lodging->rooms()->with('media')->latest()->get();

        return LodgingRoomResource::collection($rooms);
    }

    public function store(StoreLodgingRoomRequest $request, Lodging $lodging)
    {
        $validated = $request->validated();

        $validated['currency'] = $validated['currency'] ?? 'USD';
        
        $room = $lodging->rooms()->create($validated);

        return new LodgingRoomResource($room->fresh());
    }

    public function update(UpdateLodgingRoomRequest $request, Lodging $lodging, LodgingRoom $room)
    {
        $validated = $request->validated();

        $room->update($validated);

        return new LodgingRoomResource($room->fresh());
    }

    public function destroy(Lodging $lodging, LodgingRoom $room)
    {
        if ($lodging->host_id !== Auth::id() || $room->lodging_id !== $lodging->id) {
            abort(403, 'Unauthorized');
        }

        $room->delete();

        return response()->json(['message' => 'Room deleted successfully']);
    }
}
