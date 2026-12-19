<?php

namespace Tests\Feature\Security;

use App\Enums\PropertyStatus;
use App\Models\Property;
use App\Models\User;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

/** Owner-supplied video and tour links open in visitors' browsers, so only web addresses are kept. */
class ListingLinkSchemeTest extends TestCase
{
    use RefreshDatabase;

    public static function nonWebLinks(): array
    {
        return [
            'ftp' => ['ftp://files.example.com/tour.mp4'],
            'file' => ['file:///etc/passwd'],
            'mailto' => ['mailto:someone@example.com'],
            'ssh' => ['ssh://example.com'],
        ];
    }

    #[DataProvider('nonWebLinks')]
    public function test_video_and_tour_links_must_be_web_addresses(string $link): void
    {
        [$editor, $property] = $this->editorAndProperty();

        $this->actingAs($editor, 'sanctum')
            ->patchJson("/api/v1/owner/properties/{$property->public_id}", ['video_url' => $link, 'virtual_tour_url' => $link])
            ->assertUnprocessable()->assertJsonValidationErrors(['video_url', 'virtual_tour_url']);
    }

    public function test_http_and_https_links_are_accepted(): void
    {
        [$editor, $property] = $this->editorAndProperty();

        $this->actingAs($editor, 'sanctum')
            ->patchJson("/api/v1/owner/properties/{$property->public_id}", [
                'video_url' => 'https://www.youtube.com/watch?v=abc', 'virtual_tour_url' => 'http://tours.example.com/1',
            ])->assertOk();
        $this->assertSame('https://www.youtube.com/watch?v=abc', $property->fresh()->video_url);
    }

    private function editorAndProperty(): array
    {
        $this->seed(BasePermissionsSeeder::class);
        $editor = User::factory()->create(['status' => 'active']);
        $editor->assignRole('admin');
        $editor->givePermissionTo(['admin.verify_users', 'properties.approve']);

        return [$editor, Property::factory()->create(['status' => PropertyStatus::Approved])];
    }
}
