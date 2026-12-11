<?php

namespace App\Console\Commands;

use App\Models\Lodging;
use App\Models\LodgingRoom;
use App\Models\Property;
use App\Models\Room;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use RuntimeException;
use Spatie\MediaLibrary\MediaCollections\Models\Media;

class RecoverListingPhotos extends Command
{
    protected $signature = 'media:recover-listing-photos {--id=* : Limit recovery to media IDs} {--dry-run : Preview without copying or updating records}';

    protected $description = 'Copy listing gallery photos from private local disks to the public photo disk, retaining original files';

    public function handle(): int
    {
        $target = config('photos.disk', 'public');
        if (config("filesystems.disks.{$target}.visibility") !== 'public') {
            $this->error('LISTING_PHOTO_DISK must name a disk with public visibility.');

            return self::FAILURE;
        }
        $types = array_map(fn ($class) => (new $class)->getMorphClass(), [Property::class, Lodging::class, Room::class, LodgingRoom::class]);
        $failed = 0;
        Media::whereIn('model_type', $types)->where('collection_name', 'gallery')
            ->whereIn('mime_type', ['image/jpeg', 'image/png', 'image/webp'])->whereIn('disk', ['private', 'local'])
            ->when($this->option('id'), fn ($query) => $query->whereIn('id', $this->option('id')))
            ->orderBy('id')->eachById(function ($candidate) use ($target, &$failed): void {
                try {
                    DB::transaction(function () use ($candidate, $target): void {
                        $media = Media::whereKey($candidate->id)->lockForUpdate()->first();
                        if (! $media || ! in_array($media->disk, ['private', 'local'], true) || ! $media->model) {
                            return;
                        }
                        $key = $media->getPathRelativeToRoot();
                        if (str_starts_with($key, '/') || str_contains($key, '\\') || str_contains($key, ':')
                            || preg_match('#(^|/)\.\.(/|$)#', $key)) {
                            throw new RuntimeException('Unsafe media path');
                        }
                        $source = Storage::disk($media->disk);
                        $destination = Storage::disk($target);
                        if (! $source->exists($key)) {
                            throw new RuntimeException('Source file missing');
                        }
                        if ($this->option('dry-run')) {
                            $this->line("Photo {$media->id}: would copy from {$media->disk} to {$target}; original retained.");

                            return;
                        }
                        if (! $destination->exists($key)) {
                            $stream = $source->readStream($key);
                            if (! is_resource($stream)) {
                                throw new RuntimeException('Source unreadable');
                            }
                            try {
                                if (! $destination->put($key, $stream, ['visibility' => 'public'])) {
                                    throw new RuntimeException('Copy failed');
                                }
                            } finally {
                                fclose($stream);
                            }
                        }
                        // Never overwrite an existing destination or repoint a row to different bytes.
                        if ($this->checksum($source, $key) !== $this->checksum($destination, $key)) {
                            throw new RuntimeException('Destination differs');
                        }
                        $media->forceFill(['disk' => $target])->saveQuietly();
                        $this->line("Photo {$media->id}: recovered; original retained.");
                    });
                } catch (\Throwable) {
                    $failed++;
                    $this->warn("Photo {$candidate->id}: could not recover. Check the source file, destination and permissions; its record was not changed.");
                }
            });

        $this->info($this->option('dry-run') ? 'Preview complete. No files or records changed.' : 'Recovery complete. Private identity evidence was not included.');

        return $failed ? self::FAILURE : self::SUCCESS;
    }

    private function checksum($disk, string $key): string
    {
        $stream = $disk->readStream($key);
        if (! is_resource($stream)) {
            throw new RuntimeException('File unreadable');
        }
        try {
            $hash = hash_init('sha256');
            hash_update_stream($hash, $stream);

            return hash_final($hash);
        } finally {
            fclose($stream);
        }
    }
}
