<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Http\Requests\Property\StorePropertyRoomRequest;
use App\Http\Requests\Property\UpdatePropertyRoomRequest;
use App\Http\Resources\RoomResource;
use App\Models\Property;
use App\Models\Room;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class OwnerPropertyRoomController extends Controller
{
    public function index(Request $request, Property $property)
    {
        $this->authorize('view', $property);
        // Only return rooms for this property
        return RoomResource::collection($property->rooms()->latest()->get());
    }

    public function store(StorePropertyRoomRequest $request, Property $property): RoomResource
    {
        $validated = $request->validated();

        $room = $property->rooms()->create([
            ...$validated,
            'currency' => $validated['currency'] ?? 'USD',
            'is_available' => $validated['is_available'] ?? true,
        ]);

        return new RoomResource($room);
    }

    public function update(UpdatePropertyRoomRequest $request, Property $property, Room $room): RoomResource
    {
        $validated = $request->validated();

        $room->update($validated);

        return new RoomResource($room->fresh());
    }

    public function destroy(Request $request, Property $property, Room $room): JsonResponse
    {
        $this->authorize('update', $property);

        if ($room->property_id !== $property->id) {
            abort(404);
        }

        $room->delete();

        return response()->json([
            'message' => 'Room deleted successfully.'
        ]);
    }
}
