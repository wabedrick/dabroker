<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class DeviceTokenController extends Controller
{
    public function update(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'device_token' => ['required', 'string', 'max:500'],
        ]);

        $user = $request->user();
        // One phone, one account: when someone else signs in on this phone,
        // the previous account stops receiving pushes on it.
        User::where('device_token', $validated['device_token'])->whereKeyNot($user->id)
            ->update(['device_token' => null]);
        $user->update([
            'device_token' => $validated['device_token'],
        ]);

        return response()->json([
            'message' => 'Device token updated successfully',
            'device_token' => $user->device_token,
        ]);
    }
}
