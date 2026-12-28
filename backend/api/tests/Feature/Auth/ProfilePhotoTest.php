<?php

namespace Tests\Feature\Auth;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class ProfilePhotoTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        Storage::fake('public');
    }

    public function test_a_person_can_add_replace_and_remove_their_photo(): void
    {
        $user = User::factory()->create();
        $this->actingAs($user, 'sanctum');
        $this->getJson('/api/v1/profile')->assertOk()->assertJsonPath('data.avatar', '');

        $first = $this->postJson('/api/v1/profile/photo', ['file' => UploadedFile::fake()->image('me.jpg', 1600, 1200)])
            ->assertOk()->assertJsonPath('data.id', $user->id)->json('data.avatar');
        $this->assertStringEndsWith('.webp', $first);
        $media = $user->fresh()->getMedia('avatar')->sole();
        $this->assertSame('image/webp', $media->mime_type);
        $this->assertSame([640, 480], array_slice(getimagesize($media->getPath()), 0, 2));
        // The uploaded name can hold private details, so it is not kept.
        $this->assertSame('Profile photo', $media->name);

        $second = $this->postJson('/api/v1/profile/photo', ['file' => UploadedFile::fake()->image('new.png', 50, 50)])
            ->assertOk()->json('data.avatar');
        $this->assertNotSame($first, $second);
        $this->assertCount(1, Storage::disk('public')->allFiles());
        // Each real request loads the account afresh.
        $this->actingAs($user->fresh(), 'sanctum');
        $this->getJson('/api/v1/profile')->assertJsonPath('data.avatar', $second);

        $this->deleteJson('/api/v1/profile/photo')->assertOk()->assertJsonPath('data.avatar', '');
        $this->assertSame([], Storage::disk('public')->allFiles());
        $this->deleteJson('/api/v1/profile/photo')->assertOk();
    }

    public function test_other_files_and_guests_are_refused(): void
    {
        $file = UploadedFile::fake()->image('me.jpg');
        $this->postJson('/api/v1/profile/photo', ['file' => $file])->assertUnauthorized();
        $this->deleteJson('/api/v1/profile/photo')->assertUnauthorized();

        $user = User::factory()->create();
        $this->actingAs($user, 'sanctum');
        $this->postJson('/api/v1/profile/photo')->assertJsonValidationErrors('file');
        $this->postJson('/api/v1/profile/photo', ['file' => UploadedFile::fake()->create('cv.pdf', 10, 'application/pdf')])->assertJsonValidationErrors('file');
        $this->postJson('/api/v1/profile/photo', ['file' => UploadedFile::fake()->createWithContent('fake.jpg', '<?php echo 1;')])->assertUnprocessable();
        $this->assertSame([], Storage::disk('public')->allFiles());
    }

    public function test_one_persons_photo_never_changes_anothers(): void
    {
        $other = User::factory()->create();
        $this->actingAs($other, 'sanctum')->postJson('/api/v1/profile/photo', ['file' => UploadedFile::fake()->image('a.jpg')])->assertOk();
        $user = User::factory()->create();
        $this->actingAs($user, 'sanctum')->deleteJson('/api/v1/profile/photo', ['user_id' => $other->id])->assertOk();
        $this->assertCount(1, $other->fresh()->getMedia('avatar'));
    }
}
