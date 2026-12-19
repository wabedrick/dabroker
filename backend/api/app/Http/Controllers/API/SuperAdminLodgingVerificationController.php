<?php

namespace App\Http\Controllers\API;

use App\Actions\Verification\VerifyLodgingInPersonAction;
use App\Http\Controllers\Controller;
use App\Models\Lodging;
use Illuminate\Http\Request;

class SuperAdminLodgingVerificationController extends Controller
{
    public function __invoke(Request $request, Lodging $lodging, VerifyLodgingInPersonAction $verify)
    {
        abort_unless($request->user()->hasRole('super_admin'), 403, 'Only a super admin can verify a lodging in person.');
        abort_if((int) $lodging->host_id === (int) $request->user()->id, 403, 'A separate super admin must verify your lodging.');
        $data = $request->validate([
            'reason' => 'required|string|min:10|max:1000',
            'in_person_confirmed' => 'required|accepted',
            'location_confirmed' => 'required|accepted',
        ]);
        $case = $verify($request->user(), $lodging, $data['reason']);

        return response()->json(['message' => 'Host identity and lodging ownership review are complete.',
            'data' => ['id' => $case->public_id, 'status' => $case->status]])->header('Cache-Control', 'private, no-store');
    }
}
