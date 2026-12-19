<?php

namespace Tests\Feature\Security;

use App\Models\Lodging;
use App\Models\User;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/** Public reviews show who wrote them, never how to reach that person. */
class RatingPrivacyTest extends TestCase
{
    use RefreshDatabase;

    public function test_guests_reading_reviews_do_not_receive_reviewer_contact_details(): void
    {
        $this->seed(BasePermissionsSeeder::class);
        $lodging = Lodging::factory()->create(['status' => 'approved', 'is_available' => true]);
        $reviewer = User::factory()->create(['name' => 'Rita Reviewer', 'email' => 'rita@example.test', 'phone' => '+256700000123']);
        $reviewer->assignRole('buyer');
        $lodging->ratings()->create(['user_id' => $reviewer->id, 'rating' => 5, 'review' => 'Lovely stay.']);

        $response = $this->getJson("/api/v1/ratings?rateable_type=lodging&rateable_id={$lodging->public_id}")->assertOk()
            ->assertJsonPath('data.0.user.name', 'Rita Reviewer')
            ->assertJsonPath('data.0.review', 'Lovely stay.');

        $this->assertStringNotContainsString('rita@example.test', $response->getContent());
        $this->assertStringNotContainsString('+256700000123', $response->getContent());
        $response->assertJsonMissingPath('data.0.user.permissions')
            ->assertJsonMissingPath('data.0.user.metadata')
            ->assertJsonMissingPath('data.0.user.last_login_at')
            ->assertJsonMissingPath('data.0.user.bio');
    }
}
