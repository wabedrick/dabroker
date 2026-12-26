# Listing photo storage

New property, lodging and room uploads are processed before Media Library saves them. MySQL contains the paths and media metadata; image files live on the configured media disk.

- The backend preserves aspect ratio and orientation, caps the longest edge at 1920 pixels and encodes WebP at quality 78.
- Every photo is stored as the re-encoded WebP, even when it is larger than the original, because originals can carry hidden data such as GPS position. Images are never upscaled.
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
LISTING_PHOTO_DISK=public
PHOTO_MAX_EDGE=1920
PHOTO_WEBP_QUALITY=78
PHOTO_MAX_INPUT_PIXELS=24000000
```

After deploying the backend changes, run `php artisan config:cache` and reload PHP-FPM. No database migration is needed. Release the updated Flutter app for picker compression and the Properties header change.

## Gallery photo returns 404 after upload

Public gallery storage is configured separately through `LISTING_PHOTO_DISK`. Property, lodging and both room galleries use `photos.disk`; private identity evidence keeps its existing private storage. If the new variable is absent, a legacy `MEDIA_DISK` of `private`, `local` or `evidence_s3` falls back to `public` for galleries. Existing public/cloud media disk names remain supported. The uploader rejects an explicitly configured non-public photo disk rather than claiming success for an inaccessible public photo.

Older uploads may still have media rows pointing to `private` even though their files exist. The hosted demo seeders explicitly used the public disk, so demo images can work while real uploads return 404. A plain SSH-user `is_file` check can return false when PHP owns the private directory; check the specific file with administrator access before concluding it was lost.

After pulling this fix and clearing Laravel configuration, preview recovery of the affected media ID (replace `14` as appropriate):

```bash
cd /var/www/dabroker/dabroker/backend/api
php artisan optimize:clear
sudo -u www-data php artisan media:recover-listing-photos --id=14 --dry-run
sudo -u www-data php artisan media:recover-listing-photos --id=14
sudo systemctl reload php8.3-fpm
```

Use the actual PHP-FPM account if it differs from `www-data`. The recovery command copies only canonical image files from `gallery` collections belonging to properties, lodgings or their rooms, and updates their media disk after verifying matching SHA-256 hashes. It retains the source file, media ID, caption and any old conversions. It excludes other media collections, user avatars and private verification evidence. Missing files and conflicting destination files are reported without changing the corresponding media row or overwriting the destination. Repeating the command is safe. Omitting `--id` scans all eligible listing galleries; preview before doing a broader recovery.

Flutter now keeps the saved upload IDs and URLs in the returned property gallery, refreshes the owner's property lists, and uploads replacement images before deleting selected old photos. Failed replacements retain the old photos. Rebuild/restart the app after pulling the client changes. Confirm the recovered image URL responds successfully and refresh the gallery; no owner re-upload is needed when the original is present.

## Clean photos uploaded before December 2026

Some older photos were stored exactly as uploaded and can hold hidden data, such as the GPS position where they were taken. This command replaces them with clean WebP copies. It deletes the old file once the clean copy is saved, so back up the photo storage first and preview:

```bash
cd /var/www/dabroker/dabroker/backend/api
sudo -u www-data php artisan media:clean-listing-photos --dry-run
sudo -u www-data php artisan media:clean-listing-photos
```

Photo IDs, captions and order stay the same, but photo addresses change. Photos that cannot be read are listed and left alone. It is safe to run again. Originals kept on the private disk by `media:recover-listing-photos` are not touched.

## Verification

1. Upload a large JPEG to a property, lodging and each room type. Confirm the gallery still displays it and the stored file is WebP with a longest edge no greater than 1920 pixels.
2. Confirm there is one canonical media file per upload and the media row's byte size matches the file. Check that a small image is not enlarged.
3. Try a text file renamed `.jpg` and an oversized image. Expect a validation error and no stored media record.
4. Check captions, deletion and forbidden uploads to someone else's listing.
5. Open Properties: the header retains location, notifications and eligible admin controls; account actions remain in the Profile tab.

Automated backend checks: `php vendor/bin/phpunit` with GD/WebP enabled. `ListingPhotoCompressionTest` exercises all four upload endpoints, dimension/size limits and invalid uploads.
