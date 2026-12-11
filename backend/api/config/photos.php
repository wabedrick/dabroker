<?php

$legacyDisk = env('MEDIA_DISK', 'public');

return [
    // Public galleries must not inherit the application's private evidence disk.
    'disk' => env('LISTING_PHOTO_DISK', in_array($legacyDisk, ['private', 'local', 'evidence_s3'], true) ? 'public' : $legacyDisk),
    'max_edge' => (int) env('PHOTO_MAX_EDGE', 1920),
    'webp_quality' => (int) env('PHOTO_WEBP_QUALITY', 78),
    'max_input_pixels' => (int) env('PHOTO_MAX_INPUT_PIXELS', 24000000),
];
