<?php

namespace App\Http\Controllers\API;

use App\Actions\Organization\AnswerOrganizationInvitationAction;
use App\Actions\Organization\InviteOrganizationMemberAction;
use App\Actions\Organization\RemoveOrganizationMemberAction;
use App\Http\Controllers\Controller;
use App\Http\Requests\Organization\EnableOwnerCapabilityRequest;
use App\Http\Requests\Organization\InviteOrganizationMemberRequest;
use App\Http\Requests\Organization\StoreOrganizationRequest;
use App\Models\PropertyOrganization;
use App\Models\PropertyOrganizationMember;
use App\Services\MarketplaceVerificationService;
use Illuminate\Http\Request;

class PropertyOrganizationController extends Controller
{
    public function enableOwnerCapabilities(EnableOwnerCapabilityRequest $request)
    {
        $capability = $request->validated()['capability'];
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

    public function store(StoreOrganizationRequest $request)
    {
        $data = $request->validated();
        $organization = PropertyOrganization::create([...$data, 'representative_id' => $request->user()->id]);

        return response()->json(['data' => ['id' => $organization->public_id, 'legal_name' => $organization->legal_name]], 201);
    }

    public function addMember(InviteOrganizationMemberRequest $request, string $id, InviteOrganizationMemberAction $inviteOrganizationMemberAction)
    {
        $inviteOrganizationMemberAction($request->user(), $request->organization(), (int) $request->validated('user_id'));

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

    public function revokeMember(Request $request, string $id, int $userId, RemoveOrganizationMemberAction $removeOrganizationMemberAction)
    {
        $removeOrganizationMemberAction($this->ownedOrganization($request, $id), $userId);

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

    public function acceptInvitation(Request $request, string $id, AnswerOrganizationInvitationAction $answerOrganizationInvitationAction)
    {
        $answerOrganizationInvitationAction($request->user(), $id, accept: true);

        return response()->noContent();
    }

    public function declineInvitation(Request $request, string $id, AnswerOrganizationInvitationAction $answerOrganizationInvitationAction)
    {
        $answerOrganizationInvitationAction($request->user(), $id, accept: false);

        return response()->noContent();
    }

    private function ownedOrganization(Request $request, string $id): PropertyOrganization
    {
        return PropertyOrganization::query()->where('public_id', $id)
            ->where('representative_id', $request->user()->id)->firstOrFail();
    }
}
