<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Models\MarketplaceVerification;
use App\Models\PropertyOrganization;
use App\Services\MarketplaceVerificationService;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class PropertyOrganizationController extends Controller
{
    public function enableOwnerCapabilities(Request $request)
    {
        $capability = $request->validate(['capability' => 'required|in:seller,host'])['capability'];
        $request->user()->assignRole('buyer', $capability);

        return response()->noContent();
    }

    public function index(Request $request, MarketplaceVerificationService $verification)
    {
        $user = $request->user();

        return PropertyOrganization::query()
            ->where('representative_id', $user->id)
            ->orWhereHas('members', fn ($query) => $query->where('user_id', $user->id)->whereNull('revoked_at'))
            ->orderBy('legal_name')->paginate(20)
            ->through(fn (PropertyOrganization $organization) => [
                'id' => $organization->public_id, 'legal_name' => $organization->legal_name,
                'can_list' => $verification->organizationCanList($organization, $user),
            ]);
    }

    public function store(Request $request)
    {
        $data = $request->validate(['legal_name' => 'required|string|max:180']);
        $organization = PropertyOrganization::create([...$data, 'representative_id' => $request->user()->id]);

        return response()->json(['data' => ['id' => $organization->public_id, 'legal_name' => $organization->legal_name]], 201);
    }

    public function addMember(Request $request, string $id)
    {
        $data = $request->validate(['user_id' => 'required|integer|exists:users,id']);
        $organization = $this->ownedOrganization($request, $id);
        abort_if((int) $request->user()->id === (int) $data['user_id'], 422);

        DB::transaction(function () use ($organization, $data): void {
            PropertyOrganization::whereKey($organization->id)->lockForUpdate()->firstOrFail();
            $member = $organization->members()->firstOrCreate(['user_id' => $data['user_id']]);
            if ($member->revoked_at) {
                MarketplaceVerification::where('member_id', $member->id)
                    ->whereIn('status', ['pending', 'under_review', 'approved'])->update(['status' => 'suspended']);
                $member->update(['revoked_at' => null]);
            }
        });

        return response()->noContent();
    }

    public function revokeMember(Request $request, string $id, int $userId)
    {
        $organization = $this->ownedOrganization($request, $id);
        $organization->members()->where('user_id', $userId)->whereNull('revoked_at')->update(['revoked_at' => now()]);

        return response()->noContent();
    }

    private function ownedOrganization(Request $request, string $id): PropertyOrganization
    {
        return PropertyOrganization::query()->where('public_id', $id)
            ->where('representative_id', $request->user()->id)->firstOrFail();
    }
}
