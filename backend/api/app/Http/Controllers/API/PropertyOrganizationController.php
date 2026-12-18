<?php

namespace App\Http\Controllers\API;

use App\Models\User;
use App\Notifications\AccountNotification;
use App\Http\Controllers\Controller;
use App\Models\MarketplaceVerification;
use App\Models\PropertyOrganization;
use App\Models\PropertyOrganizationMember;
use App\Services\MarketplaceVerificationService;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class PropertyOrganizationController extends Controller
{
    public function enableOwnerCapabilities(Request $request)
    {
        $capability = $request->validate(['capability' => 'required|in:seller,host,professional'])['capability'];
        $request->user()->assignRole('buyer', $capability);

        return response()->noContent();
    }

    public function index(Request $request, MarketplaceVerificationService $verification)
    {
        $user = $request->user();

        return PropertyOrganization::query()
            ->where('representative_id', $user->id)
            ->orWhereHas('members', fn ($query) => $query->where('user_id', $user->id)->active())
            ->orderBy('legal_name')->paginate(20)
            ->through(fn (PropertyOrganization $organization) => [
                'id' => $organization->public_id, 'legal_name' => $organization->legal_name,
                'is_representative' => (int) $organization->representative_id === (int) $user->id,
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
        $organization = $this->ownedOrganization($request, $id);
        $data = $request->validate(['user_id' => 'required|integer|exists:users,id']);
        abort_if((int) $request->user()->id === (int) $data['user_id'], 422);

        // Adding someone sends an invitation; they get staff access only after
        // accepting it, so nobody can be made staff of an organization unasked.
        DB::transaction(function () use ($organization, $data): void {
            PropertyOrganization::whereKey($organization->id)->lockForUpdate()->firstOrFail();
            $current = $organization->members()->where('user_id', $data['user_id'])->first();
            if ($current && ! $current->revoked_at) return;
            $limit = app(\App\Services\MarketplaceEntitlements::class)->organizationStaffLimit($organization->id);
            // Open invitations hold a seat, so accepting can never exceed the limit.
            abort_if($limit !== null && $organization->members()->whereNull('revoked_at')->count() >= $limit, 422, 'The organization has reached its plan staff limit. Existing staff records are preserved.');
            $member = $organization->members()->firstOrCreate(['user_id' => $data['user_id']], ['accepted_at' => null]);
            if ($member->revoked_at) {
                MarketplaceVerification::where('member_id', $member->id)
                    ->whereIn('status', ['pending', 'under_review', 'approved'])->update(['status' => 'suspended']);
                $member->update(['revoked_at' => null, 'accepted_at' => null]);
            }
            AccountNotification::send(User::find($data['user_id']), new AccountNotification(
                'organization.member_invited', 'Invitation to join an organization',
                "{$organization->legal_name} invited you to join as staff. Open Organizations to accept or decline.",
                AccountNotification::target('organization', $organization->public_id),
            ));
        });

        return response()->noContent();
    }

    public function members(Request $request, string $id)
    {
        $organization = $this->ownedOrganization($request, $id);
        $members = $organization->members()->whereNull('revoked_at')
            ->join('users', 'users.id', '=', 'property_organization_members.user_id')
            ->orderBy('users.name')->orderBy('users.id')
            ->paginate(20, ['user_id', 'users.name', 'property_organization_members.accepted_at'])
            ->through(fn ($member) => [
                'user_id' => $member->user_id, 'name' => $member->name,
                'status' => $member->accepted_at ? 'accepted' : 'pending',
            ]);
        return response()->json($members)->header('Cache-Control', 'private, no-store');
    }

    public function revokeMember(Request $request, string $id, int $userId)
    {
        $organization = $this->ownedOrganization($request, $id);
        $member = $organization->members()->where('user_id', $userId)->whereNull('revoked_at')->first();
        if ($member) {
            $member->update(['revoked_at' => now()]);
            AccountNotification::send(User::find($userId), $member->accepted_at
                ? new AccountNotification(
                    'organization.member_removed', 'Organization access removed',
                    "Your staff access to {$organization->legal_name} was removed.",
                    AccountNotification::target('organization', $organization->public_id),
                )
                : new AccountNotification(
                    'organization.invitation_withdrawn', 'Invitation withdrawn',
                    "{$organization->legal_name} withdrew its staff invitation.",
                    AccountNotification::target('organization', $organization->public_id),
                ));
        }

        return response()->noContent();
    }

    /** Staff invitations waiting for this account's answer. */
    public function invitations(Request $request)
    {
        $invitations = PropertyOrganizationMember::query()->pending()
            ->where('user_id', $request->user()->id)
            ->with('organization:id,public_id,legal_name')
            ->latest('updated_at')->paginate(20)
            ->through(fn (PropertyOrganizationMember $member) => [
                'id' => $member->organization->public_id,
                'legal_name' => $member->organization->legal_name,
                'invited_at' => $member->updated_at,
            ]);

        return response()->json($invitations)->header('Cache-Control', 'private, no-store');
    }

    public function acceptInvitation(Request $request, string $id)
    {
        return $this->answerInvitation($request, $id, accept: true);
    }

    public function declineInvitation(Request $request, string $id)
    {
        return $this->answerInvitation($request, $id, accept: false);
    }

    private function answerInvitation(Request $request, string $id, bool $accept)
    {
        $user = $request->user();
        DB::transaction(function () use ($user, $id, $accept): void {
            $organization = PropertyOrganization::where('public_id', $id)->lockForUpdate()->firstOrFail();
            $member = $organization->members()->pending()->where('user_id', $user->id)->firstOrFail();
            $member->update($accept ? ['accepted_at' => now()] : ['revoked_at' => now()]);
            AccountNotification::send(User::find($organization->representative_id), $accept
                ? new AccountNotification(
                    'organization.invitation_accepted', 'Staff invitation accepted',
                    "{$user->name} accepted your invitation to join {$organization->legal_name}.",
                    AccountNotification::target('organization', $organization->public_id),
                )
                : new AccountNotification(
                    'organization.invitation_declined', 'Staff invitation declined',
                    "{$user->name} declined your invitation to join {$organization->legal_name}.",
                    AccountNotification::target('organization', $organization->public_id),
                ));
        });

        return response()->noContent();
    }

    private function ownedOrganization(Request $request, string $id): PropertyOrganization
    {
        return PropertyOrganization::query()->where('public_id', $id)
            ->where('representative_id', $request->user()->id)->firstOrFail();
    }
}
