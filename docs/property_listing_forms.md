# Conditional property listing forms

Flutter and web listing forms now adapt to both the property type and the sale/rent category. Laravel enforces the same requirements for new listings and classification changes. Details use the existing `properties.metadata` JSON column; size is already nullable. A migration changes the default property currency to UGX without changing existing currency values.

## Required fields

Every new listing requires a title, city, country, positive price and currency (UGX by default). Positive area and an area unit are required for land, including bank-owned land. Area is optional for other types; if supplied, it must be positive and have a unit. Existing location, photos, amenities and ownership controls remain available.

| Selection | Additional required details |
| --- | --- |
| For sale | Asking price, land tenure and title document status (including Unknown where appropriate) |
| For rent | Monthly rent amount and minimum lease in months; deposit and available-from date are optional |
| House | Bedrooms (at least 1) and bathrooms (at least 1) |
| Apartment | Bedrooms (0 allowed for a studio), bathrooms and floor number (0 = ground) |
| Studio | Bathrooms and floor number |
| Land | Intended land use and plot area; no bedrooms, bathrooms or building age |
| Commercial | Commercial use; bathrooms optional |
| Office | Office layout; bathrooms optional |
| Warehouse | Ceiling height in metres and loading access; bathrooms optional |
| Hostel | Guest capacity and bathrooms |
| Rental | Residential bedrooms (0 allowed) and bathrooms; rental category only |
| Bank-owned / repossessed | For Sale is the only option; the first step requires Property the bank is selling (house, apartment, land, commercial, office, studio, warehouse or hostel); bank name, asset/listing reference and sale method are required; inherits underlying asset requirements |
| Bank auction | Auction date and reserve price, plus the bank-owned requirements |

Land amenities in both listing forms and search filters are Road Access, Water Available, Electricity Available and Fenced. Known housing amenities are excluded when saving land or applying its filters, while custom saved amenities are preserved.

Building name and building age are optional where applicable. Sale document status is descriptive; it does not approve or verify a listing. Selecting auction records the intended sale method; the separate auction management flow still creates and manages actual auctions.

## Editing and API compatibility

- Full forms save `metadata.listing_form_version = 2`.
- Switching classification removes managed fields that no longer apply. Custom contact/integration metadata remains intact.
- Empty optional detail fields are sent as null so an old deposit or building name can be cleared.
- Simple partial updates to older listings remain supported. Changing type/category or submitting managed listing details requires a complete, valid profile, merging unchanged saved details.
- Existing availability permissions, review status and publishing checks still apply.
- Web multipart requests use `metadata[field]` keys. Flutter sends nested JSON.
- Deploy the backend and distribute the updated Flutter/web clients together: older clients do not collect all newly required fields.

## Local checks

1. Create a house for sale: verify bedrooms, bathrooms, tenure, document status and asking price are required.
2. Choose rent: verify rent is per month and minimum lease is required; deposit is optional; sale document fields disappear.
3. Choose land: verify land use and plot area appear, without housing fields.
4. Choose apartment: verify floor number is required, including valid ground-floor value 0.
5. Try commercial, office, warehouse and hostel; check their respective fields from the table.
6. Choose bank-owned: confirm sale is selected and the underlying asset changes the fields. Choosing auction requires a valid auction date.
7. Submit missing, negative or invalid numbers; confirm clear errors and no new listing.
8. Save, reopen and edit each profile. Clear an optional deposit/building name and confirm it stays cleared.
9. Change an apartment rental to land for sale; confirm old room/floor/rental details are absent and custom contact details survive.
10. Confirm a new listing from an unverified owner stays pending; a verified owner's new listing is automatically approved. Check photo uploads, edits and the availability toggle. See [owner verification](property_owner_verification.md) for the one-time approval policy.

Automated checks:

```powershell
# backend/api
php vendor/bin/phpunit
# mobile_app/broker_app
flutter test test/features/properties
flutter analyze --no-fatal-infos lib/features/properties/screens/add_property_screen.dart lib/features/properties/models/property_listing_form.dart
# web_app
npm test
npm run build
```

## DigitalOcean rollout

Uganda land listings now require at least 450 m², with matching unit conversions and a separate area-precision migration. See [Uganda land plot minimum](uganda_land_plot_minimum.md) for scope, existing-listing behavior, deployment and boundary checks.

Changes are committed and pushed to GitHub; pulling to the Droplet is a separate deployment step requiring the owner's approval. After approval, pull the matching commit in `/var/www/dabroker/dabroker/backend/api`, run `php artisan migrate --force` and `php artisan optimize:clear`, and reload the installed PHP-FPM service if OPcache requires it. Build/distribute the updated Flutter application and rebuild the web app. The earlier currency migration changes the default currency to UGX; the land-area migration increases storage precision. Existing prices/currencies are not converted. Weekly/yearly rentals need a monthly amount entered on edit; the form clears those old amounts rather than relabeling them. Do not run destructive seed/reset commands.
