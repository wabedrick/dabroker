<?php

namespace Tests\Feature;

use App\Models\Property;
use App\Models\PropertyOrganization;
use App\Models\User;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

class MarketplaceReportReviewTest extends TestCase
{
    use RefreshDatabase;

    public function test_reports_require_an_independent_reviewer_and_record_the_resolution(): void
    {
        $this->seed(BasePermissionsSeeder::class);
        $owner = User::factory()->create();
        $reporter = User::factory()->create();
        $representative = User::factory()->create();
        $employee = User::factory()->create();
        $reviewer = User::factory()->create();
        foreach ([$owner, $reporter, $representative, $employee, $reviewer] as $user) {
            $user->givePermissionTo('admin.verify_users');
            $user->assignRole(\Spatie\Permission\Models\Role::findOrCreate('admin', 'web'));
        }
        $organization = PropertyOrganization::create(['legal_name' => 'Example Owners', 'representative_id' => $representative->id]);
        $organization->members()->create(['user_id' => $employee->id, 'accepted_at' => now()]);
        $property = Property::factory()->create(['owner_id' => $owner->id, 'property_organization_id' => $organization->id]);
        $this->actingAs($reporter)->postJson("/api/v1/properties/{$property->public_id}/reports",
            ['reason' => 'ownership', 'details' => 'Please investigate.'])->assertCreated();
        $report = DB::table('property_reports')->first();
        $path = "/api/v1/admin/marketplace/reports/{$report->public_id}";
        foreach ([$owner, $reporter, $representative, $employee, User::factory()->create()] as $user) {
            $this->actingAs($user)->patchJson($path, ['status' => 'dismissed', 'resolution' => 'No issue'])->assertForbidden();
        }
        $this->actingAs($reviewer)->patchJson($path, ['status' => 'under_review'])->assertNoContent();
        $this->patchJson($path, ['status' => 'resolved'])->assertUnprocessable();
        $this->patchJson($path, ['status' => 'resolved', 'resolution' => 'Evidence checked with the owner.'])->assertNoContent();
        $this->patchJson($path, ['status' => 'under_review'])->assertConflict();
        $this->assertDatabaseHas('moderation_logs', ['action' => 'property_report_reviewed',
            'performed_by' => $reviewer->id, 'reason' => 'Evidence checked with the owner.']);
        $this->assertSame($report->public_id, \App\Models\ModerationLog::latest('id')->first()->meta['report_id']);
    }
}
