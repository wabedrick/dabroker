<?php

namespace App\Actions\Marketplace;

use App\Enums\MarketplaceFeature;
use App\Models\MarketplaceFeatureFlag;
use App\Models\ModerationLog;
use App\Models\User;
use App\Services\MarketplaceRollout;
use Illuminate\Support\Facades\DB;

/**
 * Turns a feature on or off for one market or globally. A null value removes
 * the override so the scope inherits again. Only real changes are audited.
 */
final class SetMarketplaceFeatureFlagAction
{
    public function __invoke(User $administrator, string $scope, MarketplaceFeature $feature, ?bool $enabled): void
    {
        $scope = strtolower($scope) === MarketplaceRollout::GLOBAL ? MarketplaceRollout::GLOBAL : strtoupper($scope);
        abort_unless($scope === MarketplaceRollout::GLOBAL
            || DB::table('marketplace_countries')->where('code', $scope)->exists(), 404);

        abort_if($enabled === true && $feature->locked(), 409,
            'Paid plans and promotions are switched off on this server until Google Play Billing is supported.');

        DB::transaction(function () use ($administrator, $scope, $feature, $enabled): void {
            $key = ['scope' => $scope, 'feature' => $feature->value];
            $flag = MarketplaceFeatureFlag::where($key)->lockForUpdate()->first();
            $before = $flag?->enabled;
            if ($before === $enabled) {
                return;
            }

            if ($enabled === null) {
                $flag->delete();
            } else {
                $flag = MarketplaceFeatureFlag::updateOrCreate($key, ['enabled' => $enabled]);
            }
            ModerationLog::create([
                'moderatable_type' => MarketplaceFeatureFlag::class, 'moderatable_id' => $flag->id,
                'performed_by' => $administrator->id, 'action' => 'marketplace_feature_flag_changed',
                'old_values' => ['enabled' => $before], 'new_values' => ['enabled' => $enabled],
                'meta' => $key,
            ]);
        }, 3);
    }
}
