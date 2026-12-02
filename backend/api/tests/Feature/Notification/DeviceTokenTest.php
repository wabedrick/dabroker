<?php

namespace Tests\Feature\Notification;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class DeviceTokenTest extends TestCase
{
    use RefreshDatabase;

    public function test_authenticated_user_can_update_device_token(): void
    {
        $user = User::factory()->create([
            'device_token' => null,
        ]);

        Sanctum::actingAs($user);

        $response = $this->postJson('/api/v1/notifications/device-token', [
            'device_token' => 'fcm_dummy_token_123456_secure_hash',
        ]);

        $response->assertStatus(200)
            ->assertJson([
                'message' => 'Device token updated successfully',
                'device_token' => 'fcm_dummy_token_123456_secure_hash',
            ]);

        $this->assertDatabaseHas('users', [
            'id' => $user->id,
            'device_token' => 'fcm_dummy_token_123456_secure_hash',
        ]);
    }

    public function test_unauthenticated_user_cannot_update_device_token(): void
    {
        $response = $this->postJson('/api/v1/notifications/device-token', [
            'device_token' => 'fcm_dummy_token_123456_secure_hash',
        ]);

        $response->assertStatus(401);
    }

    public function test_device_token_is_required(): void
    {
        $user = User::factory()->create();
        Sanctum::actingAs($user);

        $response = $this->postJson('/api/v1/notifications/device-token', []);

        $response->assertStatus(422)
            ->assertJsonValidationErrors(['device_token']);
    }
}
