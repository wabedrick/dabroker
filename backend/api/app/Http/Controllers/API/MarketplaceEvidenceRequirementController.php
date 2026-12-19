<?php

namespace App\Http\Controllers\API;

use App\Actions\Marketplace\SaveEvidenceRequirementAction;
use App\Http\Controllers\Controller;
use App\Http\Requests\Marketplace\SaveEvidenceRequirementRequest;

class MarketplaceEvidenceRequirementController extends Controller
{
    public function update(SaveEvidenceRequirementRequest $request, string $country, SaveEvidenceRequirementAction $save)
    {
        $data = $request->validated();

        return response()->json(['data' => $save($request->user(), $country, $data)]);
    }
}
