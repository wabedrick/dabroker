<?php

namespace App\Http\Controllers\API;

use App\Actions\Verification\VerifyOwnerInPersonAction;
use App\Http\Controllers\Controller;
use App\Http\Requests\Verification\VerifyOwnerInPersonRequest;
use App\Models\Property;

class SuperAdminOwnerVerificationController extends Controller
{
    public function __invoke(VerifyOwnerInPersonRequest $request, Property $property, VerifyOwnerInPersonAction $verify)
    {
        $data = $request->validated();
        $case = $verify($request->user(), $property, $data['reason']);

        return response()->json(['message' => 'Owner identity review is complete.',
            'data' => ['id' => $case->public_id, 'status' => $case->status, 'verification_method' => $case->verification_method]])
            ->header('Cache-Control', 'private, no-store');
    }
}
