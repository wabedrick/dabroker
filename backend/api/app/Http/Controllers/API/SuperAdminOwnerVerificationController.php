<?php

namespace App\Http\Controllers\API;

use App\Actions\Verification\VerifyOwnerInPersonAction;
use App\Http\Controllers\Controller;
use App\Models\Property;
use Illuminate\Http\Request;

class SuperAdminOwnerVerificationController extends Controller
{
    public function __invoke(Request $request, Property $property, VerifyOwnerInPersonAction $verify)
    {
        abort_unless($request->user()->hasRole('super_admin'), 403, 'Only a super admin can verify an owner in person.');
        abort_if((int) $property->owner_id === (int) $request->user()->id, 403, 'A separate super admin must verify your owner account.');
        $data = $request->validate([
            'reason' => 'required|string|min:10|max:1000',
            'in_person_confirmed' => 'required|accepted',
        ]);
        $case = $verify($request->user(), $property, $data['reason']);

        return response()->json(['message' => 'Owner identity review is complete.',
            'data' => ['id' => $case->public_id, 'status' => $case->status, 'verification_method' => $case->verification_method]])
            ->header('Cache-Control', 'private, no-store');
    }
}
