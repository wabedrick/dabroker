<?php

namespace App\Http\Controllers\API;

use App\Enums\MarketplaceFeature;
use App\Http\Controllers\Controller;
use App\Models\MarketplaceFeatureFlag;
use App\Models\MarketplaceListingAllowance;
use App\Models\ModerationLog;
use App\Services\MarketplaceEntitlements;
use App\Services\MarketplaceRollout;
use Illuminate\Http\Request;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

class MarketplaceRolloutController extends Controller
{
    public function flags()
    {
        return response()->json([
            'markets' => DB::table('marketplace_countries')->orderBy('name')->get(['code', 'name']),
            'flags' => MarketplaceFeatureFlag::orderBy('scope')->orderBy('feature')->get(['scope', 'feature', 'enabled']),
            'defaults' => collect(MarketplaceFeature::cases())->mapWithKeys(fn ($feature) => [
                $feature->value => $feature->defaultEnabled(),
            ]),
        ])->header('Cache-Control', 'private, no-store');
    }

    public function setFlag(Request $request, string $scope, MarketplaceFeature $feature)
    {
        $enabled = $request->validate(['enabled' => 'present|nullable|boolean'])['enabled'];
        $scope = strtolower($scope) === MarketplaceRollout::GLOBAL ? MarketplaceRollout::GLOBAL : strtoupper($scope);
        abort_unless($scope === MarketplaceRollout::GLOBAL
            || DB::table('marketplace_countries')->where('code', $scope)->exists(), 404);

        DB::transaction(function () use ($request, $scope, $feature, $enabled): void {
            $key = ['scope' => $scope, 'feature' => $feature->value];
            $query = MarketplaceFeatureFlag::where($key);
            $flag = $query->lockForUpdate()->first();
            $before = $flag?->enabled;
            if ($before === ($enabled === null ? null : (bool) $enabled)) {
                return;
            }

            if ($enabled === null) {
                $flag->delete();
            } else {
                $flag = MarketplaceFeatureFlag::updateOrCreate($key, ['enabled' => $enabled]);
            }
            ModerationLog::create([
                'moderatable_type' => MarketplaceFeatureFlag::class, 'moderatable_id' => $flag->id,
                'performed_by' => $request->user()->id, 'action' => 'marketplace_feature_flag_changed',
                'old_values' => ['enabled' => $before], 'new_values' => ['enabled' => $enabled === null ? null : (bool) $enabled],
                'meta' => $key,
            ]);
        }, 3);

        return response()->noContent();
    }

    public function allowances()
    {
        return response()->json(MarketplaceListingAllowance::latest('id')->paginate(25))
            ->header('Cache-Control', 'private, no-store');
    }

    public function grant(Request $request, MarketplaceEntitlements $entitlements)
    {
        $data = $request->validate([
            'country_code' => 'required|size:2|exists:marketplace_countries,code',
            'user_id' => 'nullable|required_without:organization_id|prohibits:organization_id|integer|exists:users,id',
            'organization_id' => 'nullable|required_without:user_id|prohibits:user_id|integer|exists:property_organizations,id',
            'listing_limit' => 'required|integer|min:1|max:100000',
            'starts_at' => 'required|date',
            'ends_at' => 'required|date|after:starts_at|after:now',
        ]);
        $data['country_code'] = strtoupper($data['country_code']);
        foreach (['starts_at', 'ends_at'] as $boundary) {
            $data[$boundary] = Carbon::parse($data[$boundary])->setTimezone(config('app.timezone'));
        }

        $grant = DB::transaction(function () use ($request, $entitlements, $data): MarketplaceListingAllowance {
            $entitlements->lockOwner($data['organization_id'] ?? null, $data['user_id'] ?? null);
            $grant = MarketplaceListingAllowance::create($data);
            $this->auditAllowance($request, $grant, 'marketplace_listing_allowance_granted', [], $data);

            return $grant;
        }, 3);

        return response()->json(['data' => $grant], 201);
    }

    public function revoke(Request $request, string $id, MarketplaceEntitlements $entitlements)
    {
        $grant = MarketplaceListingAllowance::where('public_id', $id)->firstOrFail();
        DB::transaction(function () use ($request, $entitlements, $grant): void {
            $entitlements->lockOwner($grant->organization_id, $grant->user_id);
            $current = MarketplaceListingAllowance::whereKey($grant->id)->lockForUpdate()->firstOrFail();
            if ($current->revoked_at !== null) {
                return;
            }

            $current->update(['revoked_at' => now()]);
            $this->auditAllowance($request, $current, 'marketplace_listing_allowance_revoked',
                ['revoked_at' => null], ['revoked_at' => $current->revoked_at]);
        }, 3);

        return response()->noContent();
    }

    private function auditAllowance(Request $request, MarketplaceListingAllowance $grant, string $action, array $before, array $after): void
    {
        ModerationLog::create([
            'moderatable_type' => MarketplaceListingAllowance::class, 'moderatable_id' => $grant->id,
            'moderatable_public_id' => $grant->public_id, 'performed_by' => $request->user()->id,
            'action' => $action, 'old_values' => $before, 'new_values' => $after,
        ]);
    }
}
