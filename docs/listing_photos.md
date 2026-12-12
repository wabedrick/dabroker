# Listing photo workflow

The Flutter Property and Lodging forms share a photo editor with a cover badge, Make cover photo, Move earlier/later, deferred removal, bounded thumbnails and a lazy photo list. Progress and Retry save are displayed during an interrupted save. Existing photos stay until replacements upload successfully and the requested order is accepted. Changes take effect on Save; closing the form does not silently delete stored photos.

Each open form keeps its listing ID, queued file IDs, confirmed uploads and confirmed removals. Retry updates the acknowledged listing and skips confirmed uploads. A removed photo whose upload response was lost is resolved with its original upload token before cleanup, so it does not become a hidden gallery entry. Drafts and retry checkpoints are in memory; restarting the app does not restore them. A partly completed listing can already exist on the server. The discard prompt explains that saved work remains; owners can reopen that listing from their management screen.

Backend additions:

- Optional `client_request_id` UUID on property/lodging creation. It becomes the existing uniquely indexed `public_id`; replay by the same owner returns the same listing without resetting fields, approval or publication. Foreign/deleted ID collisions return 409. Existing clients that omit it retain normal creation behavior. Organization access is checked on replay.
- Optional `upload_id` UUID on gallery uploads. Requests serialize on the parent listing row and replay the existing gallery media receipt for the same token. Compression still uses the shared GD/WebP pipeline and stores one public image, with temporary processing files cleaned up. Parent and gallery ownership checks remain mandatory.
- `PUT /api/v1/owner/properties/{id}/media/order` and `PUT /api/v1/host/lodgings/{id}/media/order` accept `{"ids":["media-uuid", "..."]}`. The list must contain each current gallery photo exactly once. Foreign IDs, duplicates, partial lists and malformed requests are rejected. The first item is the cover. Resource arrays respect the stored order.
- Gallery DELETE is idempotent within the authorized listing. Missing photos are already removed; it cannot delete a photo from another listing or collection.
- `GET /api/v1/photo-capabilities` advertises ordering support. The app checks it while a form is open. Older/offline backends retain ordinary uploads and additions/removals, and unsupported saved-photo ordering controls are hidden. Reopening a form retries capability discovery.

After acknowledged creation, the form keeps the original listing account fixed. A replay that attempts a different listing account is rejected rather than silently reassigned. The retry guarantees for lost responses and saved-photo ordering require deploying the backend changes. The updated app alone cannot make an older server deduplicate a request. This workflow covers listing galleries; room-specific photo-management screens retain their existing behavior.

## Droplet deployment

The backend changes are prepared locally and pushed to GitHub; they are not deployed automatically by this task. No database migration or new dependency is needed. On the existing Nginx/PHP-FPM Droplet:

```bash
cd /var/www/dabroker/dabroker/backend/api
git status --short
git pull --ff-only origin main
composer install --no-dev --optimize-autoloader
php artisan optimize:clear
sudo systemctl reload php8.3-fpm
```

Preserve local changes if Git reports them; do not reset the checkout. Use the installed PHP-FPM service version if it differs from 8.3. Reopen the app's form after deployment. This is a code update; existing media records/files and listing IDs are retained. Public listing-photo storage and GD/WebP configuration remain unchanged.

## Validation and local testing

Validation: all 302 Flutter tests passed, the 346-test backend suite completed with one skipped test, and final focused photo/ownership checks passed. Static analysis reported no errors or warnings (Material import notices remain); changed PHP files passed Pint, and the hosted-staging Android debug build passed. Tests use SQLite `:memory:`, fake public storage, mocked HTTP and generated demo images. No hosted listing is created or changed by automated checks. Coverage includes create/upload replay, cross-owner denial, malformed gallery order, compression, lost responses, partial replacement failure, removal cleanup, repeated saves, disposal, old metadata, cover/order controls, narrow screens, large text and bounded image decoding.

After deployment, use demo listings to check:

1. Add several photos, change the cover/order, save, and reopen both a Property and a Lodging.
2. Interrupt an upload, then Retry save in the same open form. Confirm one listing and one copy of each photo remain.
3. Replace an existing photo while offline; it must remain stored until the replacement and save succeed.
4. Remove a photo, save, and reopen. Confirm the chosen cover still appears first in browse cards and details.
5. Repeat with large text and both themes. Check that a non-owner cannot upload, reorder or delete another owner's gallery.

Real device/network behavior and MySQL lock contention need deployment-environment checks. The local tests establish correctness under SQLite and simulated failures, not a universal performance or filesystem-transaction guarantee.
