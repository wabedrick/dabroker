# Date-based lodging room inventory

Confirmed bookings reserve `rooms_count` for their check-in/check-out window. The configured lodging `total_rooms` and room-type `quantity` remain permanent inventory, rather than being decremented in the database. This prevents future dates losing capacity and makes cancellation restore availability automatically. Pending and cancelled requests do not reserve rooms. Checkout day is excluded; historical completed stays continue to occupy their original nights only.

For example, a hotel with five rooms (three doubles and two suites) has three remaining rooms after two doubles are confirmed for the selected stay: one double and two suites. Cancelling that reservation restores five, three and two. Non-overlapping dates retain their original availability.

## Customer experience

- The lodging detail screen uses the browse dates when present, otherwise today through tomorrow. The availability panel labels the dates, shows the total remaining, and offers Change dates and Refresh availability.
- Every room-type card shows its remaining count for those dates. Sold-out types offer Check other dates; their booking submission remains disabled until available dates are selected. Room details include the availability snapshot and dates, with a reminder that booking checks again.
- The visible lodging screen refreshes every 30 seconds, on app resume and when returning from a booking dialog. Background polling stops while the app is inactive and skips covered routes. Requests for older selections cannot overwrite newer screen results.
- The booking dialog starts with the selected dates, fetches fresh inventory and caps the room counter using that room type plus the shared hotel capacity. Date changes update the main availability selection. Failed/unknown availability blocks submission and offers Retry availability.
- A request is described as pending, rather than claiming rooms were reserved. Host confirmation rechecks inventory under the existing database locks. A competing request can fail confirmation if another booking took the final room.
- Host room management labels quantity as total rooms, rather than “Available”. Configure both the lodging total and each room-type quantity accurately; the existing shared lodging limit remains enforced.

## API and consistency

`GET /api/v1/lodgings/{public_id}/availability?check_in=YYYY-MM-DD&check_out=YYYY-MM-DD` retains `available_rooms` and adds `check_in`, `check_out` and a `rooms` list containing public ID, name, room type, total rooms and available rooms. Optional `lodging_room_id` scopes the top-level count to a room type belonging to the lodging.

The total and room-type counts use one overlapping-booking snapshot and peak nightly occupancy. Blocked lodging nights and disabled room types return zero. Public callers cannot inspect unpublished lodging inventory. Responses use `private, no-store`; Flutter bypasses caching and offline fallback for availability requests.

Dated lodging search now uses the same half-open stay boundaries, peak occupancy, confirmed/completed statuses and blocked-night rules. Separate consecutive stays are not summed as though they occurred on the same night. Date comparisons are normalized for MySQL and SQLite storage representations.

## Rollout and review

Update the Flutter app and the Droplet backend. No new migration, environment variable or dependency is needed. Production has not been deployed by the agent.

```sh
cd /var/www/dabroker/dabroker/backend/api
git pull --ff-only origin main
php artisan optimize:clear
sudo systemctl reload php8.3-fpm
```

Use demo bookings to check:

1. Select dates on a hotel with at least two room types. Check total and per-type counts.
2. Submit a pending request. Verify counts remain unchanged.
3. Confirm it as the host. Refresh as a customer, or wait for the visible screen's next automatic refresh. Verify only the relevant dates and type lose capacity.
4. Try another pending request for the final room type. Confirming it after the type sells out must fail, even if other types remain.
5. Cancel as the guest. Verify availability returns and permanent quantities did not change.
6. Check non-overlapping dates, checkout-day arrivals, blocked nights and both themes with large text.
7. Disconnect the network. Confirm availability is shown as unavailable to check, and booking cannot use an old cached count.

Backend validation uses isolated in-memory SQLite with mail captured locally. Twenty-two booking, availability and demo-seeder tests passed with 167 assertions. The existing MySQL/pcntl concurrency test requires a Linux MySQL integration runner; it was not run against a live database. No real booking or lodging was changed during testing.

The complete Flutter suite passed all 439 tests. Focused coverage includes both themes with enlarged text, a room-type booking counter capped below the hotel's remaining total, automatic refresh to sold-out after a simulated confirmation, date selection, existing reservations and a real Dio cache-interceptor test proving no cached/offline fallback count is used. Targeted analysis reported no errors or warnings; seven informational Material import deprecations remain. The Android debug build against the hosted staging API passed and its embedded inventory sources were verified against the workspace. This work does not claim a new frame-time benchmark.
