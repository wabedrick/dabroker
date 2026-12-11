<?php

namespace App\Services;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Str;
use Illuminate\Validation\ValidationException;
use Spatie\Image\Enums\Fit;
use Spatie\Image\Enums\ImageDriver;
use Spatie\Image\Image;
use Spatie\MediaLibrary\HasMedia;
use Spatie\MediaLibrary\MediaCollections\Models\Media;

class ListingPhotoStorage
{
    public function store(Model&HasMedia $model, UploadedFile $upload, ?string $caption = null): Media
    {
        $disk = config('photos.disk', 'public');
        abort_unless(config("filesystems.disks.{$disk}.visibility") === 'public', 503,
            'Listing photo storage is unavailable. Please contact support.');
        abort_unless(extension_loaded('gd') && function_exists('imagewebp'), 503, 'Photo processing is temporarily unavailable. Please try again later.');
        $input = $upload->getRealPath();
        $dimensions = @getimagesize($input);
        if (! $dimensions || ! in_array($dimensions['mime'] ?? '', ['image/jpeg', 'image/png', 'image/webp'], true)) {
            throw ValidationException::withMessages(['file' => 'Choose a valid JPEG, PNG or WebP photo.']);
        }
        [$width, $height] = $dimensions;
        if ($width < 1 || $height < 1 || $width * $height > config('photos.max_input_pixels', 24000000)) {
            throw ValidationException::withMessages(['file' => 'This photo is too large to process. Choose a smaller photo.']);
        }
        $edge = max(320, min(4096, (int) config('photos.max_edge', 1920)));
        $quality = max(40, min(90, (int) config('photos.webp_quality', 78)));
        $inputBytes = $upload->getSize();
        $memoryLimit = ini_parse_quantity((string) ini_get('memory_limit'));
        // Bound decoded image and rotation/resize buffers before GD allocates them.
        $estimatedMemory = $width * $height * 8 + min($width, $edge) * min($height, $edge) * 4 + $inputBytes + 16 * 1024 * 1024;
        if ($memoryLimit > 0 && memory_get_usage(true) + $estimatedMemory > $memoryLimit) {
            throw ValidationException::withMessages(['file' => 'This photo is too large to process. Choose a smaller photo.']);
        }
        $temporary = tempnam(sys_get_temp_dir(), 'dabroker-photo-');
        if ($temporary === false) {
            abort(503, 'Photo processing is temporarily unavailable. Please try again later.');
        }
        try {
            try {
                // GD auto-orients from EXIF; Max preserves aspect ratio without upscaling.
                $image = Image::useImageDriver(ImageDriver::Gd)->loadFile($input)
                    ->fit(Fit::Max, $edge, $edge)->quality($quality)->format('webp')->save($temporary);
            } catch (\Spatie\Image\Exceptions\CouldNotLoadImage $error) {
                throw ValidationException::withMessages(['file' => 'This photo could not be read. Choose another photo.']);
            }
            clearstatcache(true, $temporary);
            $outputBytes = filesize($temporary);
            abort_unless($outputBytes > 0, 503, 'Photo processing failed. Please try again.');
            // Keep an already-small source when re-encoding would take more space.
            $useCompressed = $width > $edge || $height > $edge || $outputBytes < $inputBytes;
            $source = $useCompressed ? $temporary : $input;
            $extension = $useCompressed ? 'webp' : match ($dimensions['mime']) {
                'image/jpeg' => 'jpg', 'image/png' => 'png', default => 'webp',
            };

            return $model->addMedia($source)
                ->usingName(Str::limit(pathinfo($upload->getClientOriginalName(), PATHINFO_FILENAME), 200, ''))
                ->usingFileName(Str::uuid().'.'.$extension)
                ->withCustomProperties([
                    'caption' => $caption,
                    'photo_optimization' => [
                        'version' => 1, 'upload_bytes' => $inputBytes,
                        'stored_bytes' => $useCompressed ? $outputBytes : $inputBytes,
                        'width' => $useCompressed ? $image->getWidth() : $width,
                        'height' => $useCompressed ? $image->getHeight() : $height,
                    ],
                ])->toMediaCollection('gallery');
        } finally {
            // Media Library moves the selected file; remove any unused temporary output.
            if (is_file($temporary)) {
                unlink($temporary);
            }
        }
    }
}
