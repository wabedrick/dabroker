<?php

namespace Tests\Feature\Admin;

use App\Enums\PropertyStatus;
use App\Models\Lodging;
use App\Models\ModerationLog;
use App\Models\Property;
use App\Models\User;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/** Every staff decision on a listing leaves an audit entry naming who made it. */
class ListingModerationLogTest extends TestCase
{
    use RefreshDatabase;

    public function test_rejections_are_logged_with_the_moderator_and_reason(): void
    {
        $this->seed(BasePermissionsSeeder::class);
        $moderator = User::factory()->create(['status' => 'active'])->assignRole('admin');
        $property = Property::factory()->create(['status' => PropertyStatus::Pending]);
        $lodging = Lodging::factory()->create(['status' => 'pending']);

        $this->actingAs($moderator, 'sanctum')
            ->postJson("/api/v1/admin/properties/{$property->public_id}/reject", ['reason' => 'Blurry photos'])->assertOk();
        $this->actingAs($moderator, 'sanctum')
            ->postJson("/api/v1/admin/lodgings/{$lodging->public_id}/reject", ['reason' => 'Wrong address'])->assertOk();

        foreach ([[$property, 'property_rejected', 'Blurry photos'], [$lodging, 'lodging_rejected', 'Wrong address']] as [$listing, $action, $reason]) {
            $log = ModerationLog::where('moderatable_type', $listing::class)->where('moderatable_id', $listing->id)->sole();
            $this->assertSame([$action, $reason, $moderator->id], [$log->action, $log->reason, (int) $log->performed_by]);
            $this->assertSame(['pending', 'rejected'], [$log->previous_status, $log->new_status]);
            $this->assertSame(['status' => 'rejected'], $log->new_values);
            $this->assertSame($moderator->id, (int) $listing->fresh()->approved_by);
        }
    }
}
