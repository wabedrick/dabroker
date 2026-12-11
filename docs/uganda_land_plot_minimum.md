# Uganda land plot minimum

DaBroker requires at least **450 m² of total plot area** for Uganda land listings, as selected by the owner. This applies to sale and rental listings, including bank-owned properties whose underlying asset is land. Building floor areas and land outside Uganda retain their existing validation.

The [Ministry notice published by Uganda Media Centre](https://www.mediacentre.go.ug/press-room/press-statement-on-the-issuance-of-guidelines-for-the-subdivision-and-consolidation-of-land-in-uganda) describes a 450 m² minimum for new residential and commercial plots. DaBroker adopts that area as its listing floor; this check does not certify subdivision approval or decide the legal status of an existing plot. The form collects total area, not frontage or depth. Exactly 50 × 100 ft is 464.5152 m²; the imperial dimensions in the guidance are approximate.

## Units and storage

Laravel, Flutter and web use the same conversions. Minimums round upwards to eight decimal places so an accepted plot stays at or above 450 m² when stored.

| Selected unit | Minimum accepted area |
| --- | ---: |
| sqm | 450 |
| sqft | 4843.75968752 |
| acres | 0.11119743 |
| hectares | 0.045 |

Migration `2026_12_11_000002_increase_property_area_precision.php` widens `properties.size` from `DECIMAL(10,2)` to `DECIMAL(16,8)`, preserving the existing eight whole-number digits. The model returns eight decimal places; clients format area values without trailing zeros or rounding small acreage to zero. The migration's rollback intentionally retains the wider column to avoid losing saved precision.

Existing listings are not rewritten, removed or automatically withdrawn. Editing or relisting an undersized Uganda land listing requires meeting the floor. An owner can still withdraw an older undersized listing with a standalone `is_available=false` update. API validation checks the effective saved and submitted values, including partial country, unit or size changes.

## Droplet rollout

These instructions are for the owner to run during the normal deployment window. Repository changes do not deploy themselves. Pull the completed commit, then migrate before accepting listings with the updated backend:

```bash
cd /var/www/dabroker/dabroker
git pull --ff-only origin main
cd backend/api
php artisan migrate --force
php artisan optimize:clear
```

Reload the installed PHP-FPM service if required by the existing OPcache setup. Build and distribute the updated Flutter app and rebuild the web client. No database reset or seeding is required.

## Verification

- Try Uganda land at 449.99 sqm: submission must fail with the minimum shown. At 450 sqm it must pass when all other required fields are valid.
- Repeat immediately below and at each boundary in the unit table. Save, reopen and verify the stored value, including acres and hectares.
- Repeat for rental land and bank-owned land. A house with a smaller optional floor area and land in another country should retain their existing behavior.
- Submit a partial update changing only country, size or unit; it must not bypass the rule. Withdraw an older undersized listing, then confirm relisting is blocked.
- Automated coverage: `UgandaLandPlotTest`, `PropertyListingFormTest`, Flutter property-form/unit tests, and web listing tests. The CI MySQL job also runs `UgandaLandPlotTest` to check MySQL decimal persistence; local backend verification uses isolated SQLite memory databases.
