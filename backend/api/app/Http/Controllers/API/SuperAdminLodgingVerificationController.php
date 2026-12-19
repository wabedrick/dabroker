<?php

namespace App\Http\Controllers\API;

use App\Actions\Verification\VerifyLodgingInPersonAction;
use App\Http\Controllers\Controller;
use App\Http\Requests\Verification\VerifyLodgingInPersonRequest;
use App\Models\Lodging;

class SuperAdminLodgingVerificationController extends Controller
{
    public function __invoke(VerifyLodgingInPersonRequest $request, Lodging $lodging, VerifyLodgingInPersonAction $verify)
    {
        $data = $request->validated();
        $case = $verify($request->user(), $lodging, $data['reason']);

        return response()->json(['message' => 'Host identity and lodging ownership review are complete.',
            'data' => ['id' => $case->public_id, 'status' => $case->status]])->header('Cache-Control', 'private, no-store');
    }
}
