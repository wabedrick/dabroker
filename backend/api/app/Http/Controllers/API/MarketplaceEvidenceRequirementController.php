<?php

namespace App\Http\Controllers\API;

use App\Actions\Marketplace\SaveEvidenceRequirementAction;
use App\Http\Controllers\Controller;
use Illuminate\Http\Request;

class MarketplaceEvidenceRequirementController extends Controller
{
    public function update(Request $request, string $country, SaveEvidenceRequirementAction $save)
    {
        $data = $request->validate([
            'kind' => 'required|in:property,lodging',
            'listing_type' => ['required', 'string', 'max:50', 'regex:/^(?:\*|[a-z0-9][a-z0-9 _-]*)$/D'],
            'minimum_documents' => 'required|integer|between:1,4',
            'instructions' => 'required|string|max:1500',
            'accepted_evidence' => 'sometimes|nullable|array|max:20',
            'accepted_evidence.*' => 'required|string|distinct|max:120',
        ]);

        return response()->json(['data' => $save($request->user(), $country, $data)]);
    }
}
