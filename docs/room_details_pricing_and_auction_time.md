# Room details, stay pricing and auction time

## Room details

The room page now includes the lodging's name and location, room/bed type, guest capacity per room, permanent room-type quantity, description, room-specific features, current date-based availability, shared lodging amenities and stay rules. Missing information is explicitly identified rather than inferred. Existing photos and booking actions remain available.

Guests can select dates and room quantity on the room page. Fresh availability for that specific type constrains the selection. The dates and quantity are passed into the existing booking dialog, which checks inventory again. Unknown or sold-out inventory prevents submission; the room page provides refresh and date selection. Server-side booking and confirmation checks remain authoritative.

## Pricing and taxes

The room subtotal is **rate per room per night × calendar nights × rooms**. The chosen room's price/currency take precedence over the lodging's generic rate. Room details show full monetary values rather than compact price abbreviations. The client calculates using integer minor units and BigInt multiplication; checkout is excluded, and calendar night counts do not depend on 23/25-hour daylight-saving days.

Room prices, booking estimates, lodging browse quotes, the reservation bar and booking detail subtotal are labelled as excluding taxes. Taxes are not calculated or collected by this change. The existing booking commission remains a separate server snapshot, rather than a guest surcharge. `BookingResource` adds `taxes_included: false`.

Examples checked on both client and server:

- USD 1,234.55 × 3 nights × 2 rooms = USD 7,407.30.
- USD 0.29 × 3 nights × 2 rooms = USD 1.74.
- UGX 900,000 × 200 nights × 2 rooms = UGX 360,000,000.

The last example exceeded the original MySQL `DECIMAL(10,2)` booking-total column. Migration `2026_12_14_000001_widen_booking_amount_precision` widens the total and commission columns to `DECIMAL(15,2)`, preserving existing values and nullable commissions. Requests exceeding 9,999,999,999,999.99 receive validation feedback before a booking is written. The UI offers contact with the host for such stays and disables online submission. Rollback refuses to shrink the amounts while records exceed the previous precision.

## Auction time

Auction schedules, bid timestamps and creation controls format the stored instant in the device's local zone, with an explicit UTC offset (including fractional-hour offsets). No Uganda-specific display offset is imposed. Local wall-time choices are submitted as UTC. The backend now normalizes offset-bearing start/end inputs to UTC before database storage; previously an offset could be discarded while saving a datetime column.

For example, `12:30+03:00` is stored as `09:30Z`. Devices display that same instant in their own zone. Countdown and bid deadlines keep their existing server-clock correction and server-side enforcement. Resume refreshes schedule/history formatting so cached text can be recomputed after a device-zone change, including when a network refresh fails. Hotel check-in/out remain calendar dates.

## Deployment

Both Flutter and backend changes are required. Production has not been deployed by the agent. On the Droplet:

```sh
cd /var/www/dabroker/dabroker/backend/api
git pull --ff-only origin main
php artisan migrate --force
php artisan optimize:clear
sudo systemctl reload php8.3-fpm
```

## Review checklist

1. Open a demo room with supplied bed type, features and description. Check shared lodging information is identified separately and missing details are clearly labelled.
2. Choose three nights and two rooms. Check the displayed multiplication and tax-excluded subtotal, then open booking and verify the same dates and quantity.
3. Check a fractional rate, a sold-out room, and a network failure. Confirm unknown availability cannot be submitted.
4. Check a large UGX quote after applying the migration. Confirm the recorded subtotal matches the server quote and does not include a guest commission surcharge.
5. View an auction's schedule and bid times, then view it on a device using another zone. The labels and UTC offsets should change while the auction deadline remains the same instant.
6. Open auction creation and check the chosen local time, then confirm a demo API submission stores the corresponding UTC instant. Avoid scheduling a real auction just to inspect formatting.
7. Review both themes at enlarged text size.

Backend checks use isolated in-memory SQLite with mail captured locally, rather than modifying the hosted database. The targeted backend run passed 28 tests with 174 assertions, including decimal totals, large bookings, rollback protection, and +03:00/+05:45 auction input normalization. Client tests check equivalent UTC/positive/negative-offset inputs against the host OS's local formatting; they do not change the physical phone's time-zone setting.

The focused Flutter run passed 67 checks, followed by all 446 tests in the complete suite. This includes both themes at enlarged text, room-plan handoff, sold-out inventory, pricing, existing bookings and auctions. Targeted analysis reported no errors or warnings, with 13 informational Flutter deprecation notices remaining. Pint passed for the five backend files. The Android debug build against the hosted staging API passed; its embedded room, pricing and device-time sources were verified against the workspace before installation. No live booking, auction or database migration was performed, and no new frame-time benchmark is claimed.
