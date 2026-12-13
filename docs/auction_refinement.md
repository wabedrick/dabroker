# Auction and bidding refinement

## Changes

- Countdown updates are scoped to the overview and bid controls. The gallery is not rebuilt on each tick; bid history is a lazy sliver. Clock timers dispose synchronously and pause when the app leaves the foreground.
- Detail refreshes are single flight and keep the last successful snapshot on failure. Polling runs only while the detail route is current and the app is in the foreground. Failed feed refreshes retire old page offsets.
- Auction feeds, details and bid submissions are scoped to the signed-in account. Changing accounts clears an open bid form and prevents a disposed request from reporting success for the new account.
- Before posting, the app fetches the latest auction and checks ownership, currency, deadline and minimum bid. Backend locking and validation remain authoritative when bids compete.
- Amounts accept explicit decimal values and optional thousands separators. Ambiguous shorthand is rejected. Failed submissions retain the draft; uncertain delivery requires an explicit status check and manual retry. There is no automatic POST retry or new server idempotency guarantee.
- Authenticated responses include the viewer's own participation outcome. Guests do not receive it. Bidder identities, reserve prices and other bidders' private information remain hidden. A selected bid does not imply payment, settlement or ownership transfer.

## Deployment

No database migration or new environment setting is required for this change. Older backend responses remain readable, but the new private outcome labels require the updated backend. Production deployment has not been performed.

On the Droplet, after reviewing and approving deployment:

```sh
cd /var/www/dabroker/dabroker/backend/api
git pull --ff-only origin main
php artisan optimize:clear
sudo systemctl reload php8.3-fpm
```

Install a newly built Flutter app to receive the mobile changes. These commands do not cover migration or deployment requirements of other pending changes; consult their respective notes.

## Verification

- Full Flutter regression suite: 386 tests passed. Targeted analysis found no errors or warnings; seven informational SDK deprecations remain in the analyzed files.
- Android ARMv7 debug APK built successfully against the hosted staging API. Final clock, submission, detail and bid-sheet sources were verified in its debug kernel. No device was connected, so the build was not installed.
- Focused Flutter coverage: 25 tests for layouts in both themes and large text, guest/owner restrictions, exact deadlines, grouped amounts, cached refresh failures, session changes, competing minimums, single-flight requests and uncertain delivery.
- Backend coverage: 18 auction tests, 137 assertions, using an isolated in-memory SQLite database and array mail/cache drivers. These include authenticated outcome privacy, guest omission and winner/unsold/cancelled results.
- Widget tests verify that a countdown tick preserves the gallery widget identity. This is rebuild-scope evidence, not a measured frame-rate claim. Real-device profile measurements have not been made for this stage.

## Manual checklist

1. Open Auctions as a guest, then as the seller: browsing works and neither can submit a bid.
2. As another verified account, bid at or above the latest minimum. Check the accepted receipt and leading status.
3. Bid from a second account. Refresh the first account and check its outbid status without exposed bidder identities.
4. Leave a form open across the deadline: confirmation disables. Change accounts with a form open: its previous draft and status disappear.
5. Disconnect during submission. Confirm the amount remains and delivery uncertainty is explained. Refresh before deciding whether to retry.
6. Refresh with a temporary network failure: existing auction content remains with retry guidance.
7. Complete, cancel or close a test auction through the existing backend lifecycle. Confirm the appropriate private outcome; do not treat the label as a payment receipt.
8. Check both themes, large system text, keyboard visibility, full-property navigation, gallery and saved listings.
