# Auctions restoration and marketplace UI refinement

## Where auctions are available

- **Main navigation → Auctions**, accessible to guests.
- **Properties → gavel button**, with the existing Filters shortcut retained.
- **Property details → Auctions → View property auctions**.
- Owners can use **Property details → Manage property → Schedule auction**, or the Schedule auction button in its Auctions section. The server requires an approved, available property, current owner verification and any required organization authorization.
- Profile retains its existing account, owner and appearance tools and includes an Auctions shortcut.

## Auction behavior

The listing API supports `status=all|live|upcoming|ended`, `page`, bounded `per_page`, and an optional property UUID. Filtering happens before pagination; Flutter exposes Load more. Public auction results include upcoming and finished records, not only active records.

Due scheduled auctions open and elapsed auctions close using the same `AuctionLifecycle` service from HTTP requests and `auction:close`. This removes a dependency on a perfectly timed scheduler tick for bidding. Closing is idempotent and assigns the winning bid only when the private reserve is met. No-bid or unmet-reserve auctions become unsold. Completed/cancelled/unsold auctions cannot accept bids.

The API supplies `minimum_next_bid`, `bid_increment`, `bid_count` and `server_time`. UGX uses a 1,000-unit minimum increase; other currencies use 1 unit. These are minimum increases, not an enforced multiple. Monetary values accept up to two decimal places within the existing database precision. The backend validates against the latest price under database locks and rejects bids from guests, people without a current approved identity (HTTP 403, code `identity_verification_required`), the seller, hidden properties, early requests and late requests. A stale minimum is returned with a rejected bid, and Flutter requires an explicit new confirmation rather than automatically submitting a higher amount.

Scheduling locks the property to prevent duplicate upcoming/live auctions. Times are picked locally and sent as UTC. Reserve prices and bidder identities/IP addresses remain private. Embedded property save flags are scoped to the authenticated account; personalized responses are not cached publicly.

Flutter refreshes the first auction page every 20 seconds while visible, and auction details every 15 seconds, with a ticking countdown. It avoids automatic first-page resets after the user has loaded more pages. Bid submissions refresh the displayed data. Web auction filters, status handling and minimum-bid validation use the same server contract. These refreshes are polling; they do not require a WebSocket connection. Broadcast failures after a committed bid are logged without turning an accepted bid into a misleading HTTP error.

## Other UI improvements

- Profile actions are grouped without removing owner tools or appearance settings.
- Guest bookings and host reservations share responsive, themed cards; host Confirm/Reject and detail navigation remain available.
- Booking lists and details show the saved booking currency, including when it differs from the lodging currency. The booking receipt shows the server total and removes the invented 10% split and hard-coded USD label. Confirmed bookings advance the timeline correctly.
- Inquiry cards show the other participant, wrap timestamps and retain chat navigation.
- Notifications use one category tab row, readable cards and retry states; duplicate category controls are removed while tabs and reservation actions remain.
- Booking, inquiry and notification feeds no longer delay entry based on their item index. Empty/error screens scroll on short devices and use theme colors.

## Main changed files

Backend (`backend/api/`): `app/Http/Controllers/AuctionController.php`, `app/Http/Resources/AuctionResource.php`, `app/Models/Auction.php`, `app/Services/AuctionLifecycle.php`, `app/Console/Commands/CloseEndedAuctions.php`, and `tests/Feature/AuctionFlowTest.php`.

Flutter (`mobile_app/broker_app/lib/`): auction models, repository, providers, browse/detail screens, card, new bid sheet and scheduling screen; main navigation; property browse/detail entry points; Profile; shared booking cards and guest/host booking screens; booking detail/currency DTO and generated files; booking timeline; inquiries and notifications; and `core/widgets/marketplace_status_view.dart`.

Web (`web_app/src/`): auction API/types, browse/detail pages, `lib/auctionState.ts` and responsive auction CSS. Regression tests are in Flutter's `test/features/auctions/auction_flow_test.dart`, `test/features/marketplace_ui/marketplace_ui_test.dart`, and `web_app/tests/auctionState.test.mjs`.

## Validation performed

- Laravel: 296 tests, 1,983 assertions, no failures; one MySQL-only concurrency test skipped under SQLite. The auction subset passes 15 tests with 108 assertions, including broadcaster outage handling.
- Flutter: all 133 tests pass. The 15 auction/marketplace widget tests also pass after the final pagination-refresh adjustment, covering both themes and double text size.
- Flutter analysis: no errors or warnings; the installed preview SDK reports informational Material import deprecations and style notices.
- Web: all 31 tests pass and the TypeScript/Vite production build succeeds.
- Laravel Pint passes for all six changed PHP files; Git whitespace checks pass.

## Deploy and test on the Droplet

Deploy the backend before installing the updated Flutter build or releasing the web build. No new migration is introduced in this increment; migrations from previous increments still need to be applied if they are pending.

```bash
cd /var/www/dabroker/dabroker/backend/api
git pull --ff-only origin main
composer install --no-dev --prefer-dist --optimize-autoloader
php artisan optimize:clear
php artisan config:cache
php artisan route:cache
php artisan view:cache
php artisan schedule:list
```

Reload the installed PHP-FPM service. To find its name, run `systemctl list-units --type=service --all 'php*-fpm.service'`; for a service named `php8.3-fpm.service`, reload with `sudo systemctl reload php8.3-fpm`. No Nginx configuration change is needed by this increment.

Ensure the `dabroker` user's crontab includes Laravel's scheduler entry once:

```cron
* * * * * cd /var/www/dabroker/dabroker/backend/api && php artisan schedule:run >> /dev/null 2>&1
```

HTTP access also reconciles auction states, but the scheduler is needed to settle quiet auctions without a visitor. Rebuild/install Flutter to see the restored tab. No deployment, hosted database reset, seeding or real bid was performed by the agent.

Local automated checks use SQLite and mocked Flutter HTTP calls. MySQL-specific concurrent behavior and actual devices still require external smoke testing; the existing MySQL-only test is skipped locally.

Device checklist:

1. Open Auctions as a guest; switch All/Live/Upcoming/Ended, load another page and open property details.
2. As a verified test owner, schedule an auction for an approved demo property. Verify UTC/local times, private reserve and duplicate scheduling rejection.
3. As a separate test buyer, confirm the auction asks you to verify your identity. Submit identity documents, approve them as an administrator, then place a valid bid. Try a lower bid, a stale minimum and a repeat tap. Confirm refresh shows the server price and real bid count.
4. Confirm owners cannot bid, upcoming auctions cannot be bid on early, and ended auctions reject new bids. Verify reserve-met versus unsold closure using demo records.
5. Check both themes, large text, keyboard visibility and a narrow phone across auctions, Profile, bookings, inquiries and notifications. Confirm existing owner actions, booking actions and chat links still work.
