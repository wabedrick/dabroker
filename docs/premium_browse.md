# Properties and Lodgings browse refresh

## User-visible changes

- Compact headers, scrolling search and pinned icon category filters. Properties separate rent/sale from asset type; asset type, sorting, amenities and auctions are in Filters.
- Shared photo cards: 4:3 galleries, 20dp corners, 16dp content padding, readable facts, consistent save placement and exact prices. Land omits bedrooms/bathrooms; bank listings show the underlying asset. Rent is monthly.
- Property cards say **Verified owner** only for a current approved owner identity review; this does not claim a physical inspection. Paid placements remain labeled Sponsored.
- Lodging titles appear first, with actual review counts or “Not yet reviewed.” Selected dates display the backend-calculated total for **one room at the listed rate**; room selection can change the total. This is not a reservation or availability guarantee.
- Matching Map controls; creation remains available from Profile → My Properties / My Lodgings.
- Profile groups its links into Activity, Hosting and Settings (plus Administration for staff). People can add, change or remove their own photo there and in Edit Profile (`ProfilePhotoButton`). The account ID, which an organization needs to add an employee, is in Edit Profile with a copy button.
- Hearts save to the authenticated account. Profile → Saved listings provides separate Properties and Lodgings lists, pagination, retry and removal. A failed save keeps the previous state; guests sign in first.
- Shared skeletons use theme colors and respect reduced motion. Feed cards have no index-dependent entrance delay. Refresh and pagination retain lodging dates/guests and ignore stale filter responses.

## Main files

Flutter, under `mobile_app/broker_app/lib/`:

| Area | Files |
| --- | --- |
| Shared components | `core/widgets/browse_listing_card.dart`, `browse_controls.dart`, `saved_listing_button.dart`, `skeleton_box.dart` |
| Price formatting | `core/utils/money_format.dart` (optional exact formatting; existing callers retain compact formatting) |
| Properties | `features/properties/screens/property_list_screen.dart`, `property_detail_screen.dart`; `providers/property_list_provider.dart`; `widgets/property_card.dart`, `property_card_skeleton.dart` |
| Lodgings | `features/lodgings/screens/lodging_list_screen.dart`; `providers/lodging_list_provider.dart`; `widgets/lodging_card.dart`; `data/models/lodging.dart` and its generated files |
| Profile | `features/profile/screens/profile_screen.dart`, `saved_listings_screen.dart` |

Laravel, under `backend/api/`:

| Area | Files |
| --- | --- |
| Saves | `app/Http/Controllers/API/FavoriteLodgingController.php`, `FavoritePropertyController.php`; `app/Models/Lodging.php`; `routes/api.php` |
| Browse data | `app/Http/Controllers/API/LodgingBrowseController.php`, `PropertyBrowseController.php`; `app/Http/Resources/LodgingResource.php`, `PropertyResource.php` |
| Owner identity | `app/Models/User.php`, `app/Services/MarketplaceVerificationService.php` (eager-loaded latest identity review) |
| Migration | `database/migrations/2026_12_10_000003_create_lodging_favorites.php` |

## API additions

Authenticated active accounts:

- `GET /api/v1/favorites/lodgings` — paginated saved, available, approved lodging listings.
- `POST /api/v1/favorites/lodgings/{public_id}` — idempotent save.
- `DELETE /api/v1/favorites/lodgings/{public_id}` — remove only the caller’s save.

Lodging browse/detail includes `is_favorited` for the caller. When both dates are provided, `stay_quote` contains `total`, `currency`, `nights`, `rooms: 1`, and `basis: listing_rate`, using `BookingQuoteService`. Browse validates paired dates, checkout after check-in and guest counts. Personalized browse/saved responses use `Cache-Control: private, no-store`.

## Deploy on the Droplet

Deploy the backend before releasing the updated Flutter app. From the existing application checkout:

```bash
cd /var/www/dabroker/dabroker/backend/api
git pull --ff-only origin main
composer install --no-dev --prefer-dist --optimize-autoloader
php artisan migrate --force
php artisan optimize:clear
php artisan config:cache
php artisan route:cache
php artisan view:cache
```

The new migration adds `lodging_favorites`; it does not reset or reseed existing data. Review all pending migrations before running them, as Laravel applies every outstanding migration.

Discover the PHP-FPM service with `systemctl list-units --type=service --all 'php*-fpm.service'`, then reload that service, for example `sudo systemctl reload php8.3-fpm` if its name is `php8.3-fpm.service`. Reload Nginx only when its configuration changes (`sudo nginx -t` first). Build/install the updated Flutter app to see the new screens. No production deployment was performed by the agent.

## Verification

Automated coverage lives in `backend/api/tests/Feature/PremiumBrowseTest.php` and `mobile_app/broker_app/test/features/browse/premium_browse_test.dart`.

```bash
# Backend: isolated SQLite test database, not the hosted database
php artisan test
# Flutter
flutter test
flutter analyze --no-fatal-infos
```

Backend tests cover save authorization, retry idempotency, isolation between accounts, hidden listings, current owner badges, private response headers and server-calculated date totals. Flutter tests cover 320/600dp cards in both themes at 1x/2x text, loaded feeds and filter sheets, failed-save retries, guest sign-in, shared save state, saved-list removal, retained date filters and stale requests. The local full backend run skips the MySQL-only concurrency test; this does not validate MySQL concurrency.

Device checklist:

1. Browse both screens in Light and Dark modes, with large system text and a small phone. Scroll through cards; filters should stay accessible and Map should not cover the last card.
2. Open Filters; try property type, rent/sale, sorting and a land search. Confirm no housing facts appear for land and auctions remain accessible.
3. Save a property and lodging, reopen Saved listings, restart/sign in again and confirm the saves persist. Remove a save; test a failed network request and retry.
4. Choose future lodging dates and guests, refresh and scroll to another page. Confirm dates/guests remain and the listed-rate total matches nights × nightly price.
5. Open cards, swipe real photos, use Map and contact actions. Real image downloads, map tiles, scrolling performance, TalkBack/VoiceOver and physical-device behavior still need a device smoke test.
