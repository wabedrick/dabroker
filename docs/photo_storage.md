# Listing photo storage

New property, lodging and room uploads are processed before Media Library saves them. MySQL contains the paths and media metadata; image files live on the configured media disk.

- The backend preserves aspect ratio and orientation, caps the longest edge at 1920 pixels and encodes WebP at quality 78.
- Already small images keep their original format if WebP would take more space. Images are never upscaled.
- Only the selected optimized file is stored. Unused responsive property image copies are no longer generated.
- Flutter also requests images at up to 1920 × 1920 and quality 82 from the image picker to reduce upload traffic. Backend processing applies to every client.
- Existing stored photos and private verification evidence are unchanged.
- Files over 10 MB, invalid images, images over 24 million pixels and images exceeding the PHP processing memory budget are rejected. Large photos may need resizing before upload on low-memory PHP workers.

## Configuration and Droplet setup

PHP **GD with WebP support** is required in both CLI and PHP-FPM. Install the GD package matching the Droplet's PHP version, enable it for FPM and reload that PHP-FPM service. Check the actual FPM configuration as well as CLI; they can use different extensions.

From `backend/api`, verify the CLI environment:

```sh
php -r 'var_export(extension_loaded("gd") && function_exists("imagewebp"));'
```

The result must be `true`. Without GD/WebP, photo upload returns HTTP 503 without storing the original.

Optional `.env` settings (defaults shown):

```dotenv
PHOTO_MAX_EDGE=1920
PHOTO_WEBP_QUALITY=78
PHOTO_MAX_INPUT_PIXELS=24000000
```

After deploying the backend changes, run `php artisan config:cache` and reload PHP-FPM. No database migration is needed. Release the updated Flutter app for picker compression and the Properties header change.

## Verification

1. Upload a large JPEG to a property, lodging and each room type. Confirm the gallery still displays it and the stored file is WebP with a longest edge no greater than 1920 pixels.
2. Confirm there is one canonical media file per upload and the media row's byte size matches the file. Check that a small image is not enlarged.
3. Try a text file renamed `.jpg` and an oversized image. Expect a validation error and no stored media record.
4. Check captions, deletion and forbidden uploads to someone else's listing.
5. Open Properties: the header retains location, notifications and eligible admin controls; account actions remain in the Profile tab.

Automated backend checks: `php vendor/bin/phpunit` with GD/WebP enabled. `ListingPhotoCompressionTest` exercises all four upload endpoints, dimension/size limits and invalid uploads.
