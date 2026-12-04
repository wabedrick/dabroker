<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Models\MarketplaceEvidenceRequirement;
use App\Models\ModerationLog;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class MarketplaceEvidenceRequirementController extends Controller
{
    public function update(Request $request, string $country)
    {
        $data = $request->validate([
            'kind' => 'required|in:property,lodging',
            'listing_type' => ['required', 'string', 'max:50', 'regex:/^(?:\*|[a-z0-9][a-z0-9 _-]*)$/D'],
            'minimum_documents' => 'required|integer|between:1,4',
            'instructions' => 'required|string|max:1500',
            'accepted_evidence' => 'sometimes|nullable|array|max:20',
            'accepted_evidence.*' => 'required|string|distinct|max:120',
        ]);
        $country = strtoupper($country);
        $rule = DB::transaction(function () use ($data, $country, $request) {
            abort_unless(DB::table('marketplace_countries')->where('code', $country)->lockForUpdate()->first(), 404);
            $rule = MarketplaceEvidenceRequirement::firstOrNew([
                'country_code' => $country, 'kind' => $data['kind'], 'listing_type' => $data['listing_type'],
            ]);
            $before = $rule->only(['minimum_documents', 'instructions', 'accepted_evidence']);
            $rule->fill($data);
            if ($rule->isDirty()) {
                $rule->save();
                ModerationLog::create([
                    'moderatable_type' => $rule::class, 'moderatable_id' => $rule->id,
                    'performed_by' => $request->user()->id, 'action' => 'ownership_requirements_updated',
                    'old_values' => $before, 'new_values' => $rule->only(['minimum_documents', 'instructions', 'accepted_evidence']),
                    'meta' => $rule->only(['country_code', 'kind', 'listing_type']),
                ]);
            }
            return $rule;
        }, 3);

        return response()->json(['data' => $rule]);
    }
}
