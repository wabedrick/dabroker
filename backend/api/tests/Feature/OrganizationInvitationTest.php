<?php

namespace Tests\Feature;

use App\Models\PropertyOrganization;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class OrganizationInvitationTest extends TestCase
{
    use RefreshDatabase;

    private const BASE = '/api/v1/marketplace';

    private User $representative;

    private User $invitee;

    private PropertyOrganization $org;

    protected function setUp(): void
    {
        parent::setUp();
        $this->representative = User::factory()->create();
        $this->invitee = User::factory()->create();
        $this->org = PropertyOrganization::create(['legal_name' => 'Example Owners Ltd', 'representative_id' => $this->representative->id]);
    }

    private function invite(?User $user = null): void
    {
        $this->actingAs($this->representative)
            ->postJson(self::BASE."/organizations/{$this->org->public_id}/members", ['user_id' => ($user ?? $this->invitee)->id])
            ->assertNoContent();
    }

    private function answer(string $action, ?User $as = null)
    {
        return $this->actingAs($as ?? $this->invitee)
            ->postJson(self::BASE."/organization-invitations/{$this->org->public_id}/$action");
    }

    public function test_an_invitation_grants_no_access_until_accepted(): void
    {
        Storage::fake('private');
        $this->invite();

        $this->actingAs($this->invitee)->getJson(self::BASE.'/organizations')->assertJsonCount(0, 'data');
        $this->getJson(self::BASE.'/organization-invitations')
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.id', $this->org->public_id)
            ->assertJsonPath('data.0.legal_name', 'Example Owners Ltd');
        // The representative can't file employee authorization for someone who hasn't accepted.
        $this->actingAs($this->representative)->postJson(self::BASE.'/verifications', [
            'kind' => 'authorization', 'subject' => $this->org->public_id, 'employee_id' => $this->invitee->id,
            'consent' => true, 'documents' => [UploadedFile::fake()->createWithContent('letter.pdf', "%PDF-1.4\ntest")],
        ])->assertNotFound();

        $this->answer('accept')->assertNoContent();

        $this->actingAs($this->invitee)->getJson(self::BASE.'/organizations')
            ->assertJsonPath('data.0.id', $this->org->public_id)->assertJsonPath('data.0.is_representative', false);
        $this->getJson(self::BASE.'/organization-invitations')->assertJsonCount(0, 'data');
        $this->answer('accept')->assertNotFound();
    }

    public function test_declining_closes_the_invitation_and_a_new_one_can_follow(): void
    {
        $this->invite();
        $this->answer('decline')->assertNoContent();

        $this->actingAs($this->invitee)->getJson(self::BASE.'/organization-invitations')->assertJsonCount(0, 'data');
        $this->answer('accept')->assertNotFound();
        $this->actingAs($this->representative)->getJson(self::BASE."/organizations/{$this->org->public_id}/members")
            ->assertJsonCount(0, 'data');

        $this->invite();
        $this->answer('accept')->assertNoContent();
        $this->actingAs($this->invitee)->getJson(self::BASE.'/organizations')->assertJsonCount(1, 'data');
    }

    public function test_only_the_invited_account_can_answer(): void
    {
        $this->invite();
        $stranger = User::factory()->create();

        $this->answer('accept', $stranger)->assertNotFound();
        $this->answer('accept', $this->representative)->assertNotFound();
        $this->actingAs($this->invitee)->getJson(self::BASE.'/organizations')->assertJsonCount(0, 'data');
    }

    public function test_a_withdrawn_invitation_cannot_be_accepted(): void
    {
        $this->invite();
        $this->actingAs($this->representative)
            ->deleteJson(self::BASE."/organizations/{$this->org->public_id}/members/{$this->invitee->id}")
            ->assertNoContent();

        $this->answer('accept')->assertNotFound();
        $types = $this->invitee->fresh()->notifications()->get()->map(fn ($n) => $n->data['type'])->sort()->values()->all();
        $this->assertSame(['organization.invitation_withdrawn', 'organization.member_invited'], $types);
    }
}
