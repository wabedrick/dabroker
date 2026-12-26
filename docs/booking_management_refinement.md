# Booking and reservation management

Guest bookings and host reservations now load API pages explicitly, retain cached rows during refresh failures and reset when the signed-in account changes. Per-lodging views filter the loaded records without claiming that an empty first page means there are no reservations. Load more remains available until the API's final page.

Reservation details fetch the current server record while showing the previously loaded snapshot. Changes require a current record. Both quick host actions and detail actions fetch the reservation again before asking for confirmation, prevent duplicate submissions, and check participant ownership. The existing backend remains authoritative for organization access, transitions and inventory. A host-view route flag does not grant host privileges. An account change during a confirmation hides the previous reservation and prevents submission through that dialog.

Pending requests may be confirmed or declined by their host; declining uses the backend's existing cancelled status. Guests can cancel their own pending or confirmed bookings. Hosts can cancel confirmed reservations and explicitly mark a confirmed stay completed after it finishes. No arrival tracking, refund, payment status or automatic completion policy is introduced. A decision already applied on the server refreshes the receipt without another mutation.

The detail screen shows the booked room when provided, calendar-night duration, dates, guest and room quantities, booking notes, and the server's recorded total and currency. Date and price presentation is cached outside widget builds. Guest contact offers the existing booking chat; it does not mistakenly offer the guest's own email as the host's contact. Hosts retain the supplied guest email option. Empty participant names and short references are safe.

`BookingResource` now delegates remaining-room calculations to the existing `BookingInventory` service. It uses the same checkout-exclusive date range, confirmed/completed reservations, nightly peak occupancy, blocked dates, room-type capacity and overall lodging capacity as availability and confirmation. Pending requests are not inventory holds. Remaining availability is a snapshot; confirmation still checks inventory under the existing transaction locks.

## Backend rollout

The remaining-room calculation uses the existing schema. **Booking declines and confirmed cancellations require the nullable `bookings.cancellation_reason` column.** Older records can have a null reason. Apply the migration before accepting decisions that store a reason.

After reviewing and choosing to deploy, on the Droplet:

```bash
cd /var/www/dabroker/dabroker/backend/api
git pull --ff-only origin main
reason_migration=database/migrations/2026_12_22_120000_add_cancellation_reason_to_bookings.php
php artisan migrate:status --path="$reason_migration"
php artisan migrate --path="$reason_migration" --force
php artisan migrate:status --path="$reason_migration"
php artisan optimize:clear
sudo systemctl reload php8.3-fpm
```

Confirm the migration shows `Ran`. If Laravel reports a missing attribute despite that status, check the column on the database used by the running API and confirm its queries include the field. Do not roll back a populated column. Verify a guest can open Bookings and a host can open Reservations, then open the same booking from each account. Handle unrelated pending migrations separately.

## Local checks

From `mobile_app/broker_app`:

```powershell
flutter test test/features/bookings test/features/marketplace_ui/marketplace_ui_test.dart
```

Backend feature tests cover checkout boundaries, ignored pending/cancelled requests, peak nightly occupancy, shared room capacity and blocked dates. They were run against isolated SQLite memory storage with an array mailer, not the hosted MySQL database.

Manual checks with disposable guest and host accounts:

- Request a stay, check the server total/currency and room name, and confirm that pending is described as awaiting host confirmation.
- Open guest bookings and host reservations with multiple pages. Check a lodging whose first matching reservation is on a later page; load more and retry a failed refresh.
- As the host, confirm or decline a pending request from its card. Verify dates in the dialog, cancel the dialog first, then submit once. Confirm a competing request cannot exceed available inventory.
- Open a stale pending record after it has been confirmed or cancelled elsewhere. Refresh and verify unavailable actions are not offered.
- As the guest, open Contact host and check that the guest's own email is absent. Check Chat in App still opens the booking conversation. As the host, check the supplied guest email option.
- Try cancellation, keep the booking at the confirmation step, then cancel a disposable reservation. Check that server errors remain readable and retryable.
- Switch accounts while reviewing a decision. The old reservation must disappear from the dialog and no request should be submitted for the replacement account.
- Check light and dark themes with enlarged text, long accommodation names, missing names and older records without a room count.
- After backend deployment, verify adjacent checkout/check-in stays do not incorrectly reduce availability and pending requests do not consume confirmed inventory.

No physical-device frame-rate claim is made from debug builds or widget tests.

## Validation

- All 367 Flutter tests passed. The final 30 focused booking and marketplace UI checks also passed after adding list refresh on return from details.
- All 10 backend booking/resource tests passed with 23 assertions in isolated SQLite memory storage. Pint passed for both changed PHP files.
- Targeted analysis reported no errors or warnings; informational Material import deprecation notices remain.
- The Android ARM debug APK built against the hosted staging API. Its embedded sources match the final booking card and detail screens.
- No Android device was connected for installation or an interactive device check. The Droplet has not been deployed from this session.
