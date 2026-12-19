<?php

namespace App\Actions\Marketplace;

use App\Models\MarketplaceEvidenceRequirement;
use App\Models\ModerationLog;
use App\Models\User;
use Illuminate\Support\Facades\DB;

/** Sets the ownership evidence a market asks for. Saves and audits only real changes. */
final class SaveEvidenceRequirementAction
{
    private const FIELDS = ['minimum_documents', 'instructions', 'accepted_evidence'];

    /** @param  array{kind: string, listing_type: string, minimum_documents: int, instructions: string, accepted_evidence?: ?array}  $data */
    public function __invoke(User $administrator, string $country, array $data): MarketplaceEvidenceRequirement
    {
        $country = strtoupper($country);

        return DB::transaction(function () use ($administrator, $country, $data) {
            abort_unless(DB::table('marketplace_countries')->where('code', $country)->lockForUpdate()->first(), 404);
            $rule = MarketplaceEvidenceRequirement::firstOrNew([
                'country_code' => $country, 'kind' => $data['kind'], 'listing_type' => $data['listing_type'],
            ]);
            $before = $rule->only(self::FIELDS);
            $rule->fill($data);
            if ($rule->isDirty()) {
                $rule->save();
                ModerationLog::create([
                    'moderatable_type' => $rule::class, 'moderatable_id' => $rule->id,
                    'performed_by' => $administrator->id, 'action' => 'ownership_requirements_updated',
                    'old_values' => $before, 'new_values' => $rule->only(self::FIELDS),
                    'meta' => $rule->only(['country_code', 'kind', 'listing_type']),
                ]);
            }

            return $rule;
        }, 3);
    }
}
