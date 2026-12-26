<?php

namespace App\Console\Commands;

use App\Models\Lodging;
use App\Models\LodgingRoom;
use App\Models\Property;
use App\Models\Room;
use App\Services\ListingPhotoStorage;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use RuntimeException;
use Spatie\MediaLibrary\MediaCollections\Models\Media;

/**
 * Older uploads could be stored exactly as sent, with hidden data such as the
 * GPS position where the photo was taken. This replaces them with clean copies.
 */
class CleanListingPhotos extends Command
{
    protected $signature = 'media:clean-listing-photos {--id=* : Limit cleaning to media IDs} {--dry-run : List the photos without changing them}';

    protected $description = 'Replace older listing photos that can hold hidden data, such as GPS positions, with clean copies';

    public function handle(ListingPhotoStorage $photos): int
    {
        $types = array_map(fn ($class) => (new $class)->getMorphClass(), [Property::class, Lodging::class, Room::class, LodgingRoom::class]);
        $found = $cleaned = $failed = 0;
        Media::whereIn('model_type', $types)->where('collection_name', 'gallery')
            ->when($this->option('id'), fn ($query) => $query->whereIn('id', $this->option('id')))
            ->eachById(function (Media $media) use ($photos, &$found, &$cleaned, &$failed): void {
                try {
                    $bytes = Storage::disk($media->disk)->get($media->getPathRelativeToRoot())
                        ?? throw new RuntimeException('The photo file is missing.');
                    if (! $this->canHoldHiddenData($bytes)) {
                        return;
                    }
                    $found++;
                    if ($this->option('dry-run')) {
                        $this->line("Photo {$media->id}: would be replaced with a clean copy.");

                        return;
                    }
                    $this->replace($media, $bytes, $photos);
                    $cleaned++;
                    $this->line("Photo {$media->id}: replaced with a clean copy.");
                } catch (\Throwable $error) {
                    $failed++;
                    $this->warn("Photo {$media->id}: {$error->getMessage()}");
                }
            });

        $this->info($this->option('dry-run')
            ? "Preview complete. {$found} photos need cleaning. Nothing was changed."
            : "Cleaning complete. {$cleaned} photos replaced, {$failed} failed.");

        return $failed ? self::FAILURE : self::SUCCESS;
    }

    /** Only WebP files we encoded ourselves carry no metadata chunks. */
    private function canHoldHiddenData(string $bytes): bool
    {
        $isWebp = str_starts_with($bytes, 'RIFF') && substr($bytes, 8, 4) === 'WEBP';

        return ! $isWebp || str_contains($bytes, 'EXIF') || str_contains($bytes, 'XMP ');
    }

    /** Saves the clean copy under a new name first, so a failure never loses the photo. */
    private function replace(Media $media, string $bytes, ListingPhotoStorage $photos): void
    {
        $disk = Storage::disk($media->disk);
        $oldPath = $media->getPathRelativeToRoot();
        $input = tempnam(sys_get_temp_dir(), 'dabroker-clean-');
        $clean = null;
        try {
            file_put_contents($input, $bytes);
            $clean = $photos->reencode($input);
            $name = Str::uuid().'.webp';
            $newPath = ltrim(dirname($oldPath).'/'.$name, './');
            throw_unless($disk->put($newPath, file_get_contents($clean['path']), ['visibility' => 'public']), RuntimeException::class, 'Could not save the clean copy. The photo was left as it was.');
            try {
                DB::transaction(function () use ($media, $name, $clean): void {
                    $current = Media::whereKey($media->id)->lockForUpdate()->firstOrFail();
                    $current->setCustomProperty('photo_optimization', [
                        'version' => 1, 'upload_bytes' => $current->size, 'stored_bytes' => $clean['bytes'],
                        'width' => $clean['width'], 'height' => $clean['height'],
                    ]);
                    // Quietly: Media Library would otherwise rename the old file to the new name.
                    $current->forceFill(['file_name' => $name, 'mime_type' => 'image/webp', 'size' => $clean['bytes']])->saveQuietly();
                });
            } catch (\Throwable $error) {
                $disk->delete($newPath);
                throw $error;
            }
            throw_unless($disk->delete($oldPath), RuntimeException::class, "Clean copy saved, but the old file {$oldPath} could not be deleted. Delete it by hand.");
        } finally {
            unlink($input);
            if ($clean !== null) {
                unlink($clean['path']);
            }
        }
    }
}
