# Property subscription visibility and promotions

## Search order

Default property browse and keyword search use these tiers, before pagination:

1. Currently funded, eligible **search** promotions, labelled Sponsored.
2. Approved, available properties covered by a current non-free owner subscription, labelled Priority listing when they do not already have a promotion label.
3. Other matching properties.

Type, sale/rental category, location, country, budget, amenities and map filters apply to every tier. Priority does not insert unrelated listings. Several subscribed owners share the same tier; existing publication/creation dates and a stable property ID break ties. Explicit price and nearest sorts retain their requested order, with promotion labels still shown where applicable.

Subscription priority uses current entitlement dates and status, including trial/grace access already granted by the subscription system. Pending, future, expired and fully refunded subscriptions do not grant priority. Free Owner is excluded. The owner's account and verified email must be active. Country and personal/organization scope must match the property. An organization subscription does not promote personal listings, or listings from another organization.

Standard keyword search uses Scout's database engine so matching, ranking, filters and pagination execute together in MySQL. The text-search fallback remains available. This avoids search-engine pagination or post-page rearrangement hiding an older promoted property behind newer organic pages. The separate AI search endpoint retains its existing semantic ranking.

`PropertyResource.metadata.subscription_priority` and `promotion_label` are computed by the server; editable metadata cannot grant either label. Sponsor eligibility still checks current owner verification and organization authorization. Promotion expiry, owner changes, unavailability and full refunds are evaluated when browsing, without waiting for a scheduler. Impressions count delivered sponsored results, excluding the owner's own activity; they are not unique-person metrics.

## Owner promotion flow

- Flutter: **My Properties → property menu → Promote property**.
- Website: **My Properties → Promote property** (campaign icon).

The entry is shown for approved, available properties. The dashboard loads that property's catalogue and campaign history. It shows the plan, monthly allowance, remaining boosts, reset time and standard campaign duration, with a clear reason if a reservation cannot be made. Owners can start immediately or schedule a boost within the current UTC allowance month and subscription period. History supports pagination and displays scheduled/active/expired/refunded states, impressions, views and enquiries.

Included boosts reserve existing monthly plan credits and take no additional payment. A scheduled reservation consumes a credit immediately. Retry keys remain stable for an unchanged selection, and database locks protect shared organization allowances and overlap checks. Existing funded campaigns continue to run if new reservations are paused.

Successful reservations refresh existing search results while preserving selected filters. Flutter also refreshes cached results when the subscription dashboard detects a changed plan after returning from plan selection or billing.

The existing catalogue endpoint now includes `property` and `included_boost` context:

```text
GET  /api/v1/marketplace/properties/{property-public-id}/promotion-catalog
POST /api/v1/marketplace/properties/{property-public-id}/included-boost
GET  /api/v1/marketplace/promotions?property={property-public-id}&page=1
```

Ownership is checked on the server. Organization listing managers must retain authorization before accessing shared promotion details. Allowance exhaustion, overlapping dates, inactive properties, changed verification and attempts to promote another account's property are rejected by the reservation service.

## Rollout and payments

`included_property_boosts` is a separate market feature flag, enabled by default. Admins can pause new included reservations globally or by country through the existing rollout controls. Included credits do not depend on the `paid_property_promotions` purchase flag. Owner subscription overviews and plan comparison screens now reflect this distinction and describe search priority.

Additional paid packages remain browsable. Their existing payment verification, development checkout and purchase rollout safeguards remain in place; this change does not enable live payment collection. Flutter retains its existing development checkout/history flow. The website offers included-credit reservations and package browsing. Real promotion purchases still require a verified production payment integration; MarzPay currently remains a separate sandbox integration. Prices, payment snapshots, plan terms and existing subscription periods are unchanged.

No migration or reseeding is required for this increment. On the Droplet:

```bash
cd /var/www/dabroker/dabroker/backend/api
git pull --ff-only origin main
php artisan optimize:clear
sudo systemctl reload php8.3-fpm
```

Deploy the backend before distributing the updated Flutter app and rebuilding the web app. Follow the existing backed-up deployment process for any earlier unapplied migrations. The agent has not deployed these changes to the Droplet.

## Verification

1. Use a current owner subscription and an approved available property. With many newer organic matches, confirm it appears in the subscriber tier on the first applicable page, including a one-item page and keyword search.
2. Reserve an included search boost. Confirm the property moves into the Sponsored tier, its credit is consumed once, and unchanged retries create no second reservation or payment.
3. Filter by type/category/location and budget. Confirm mismatching promoted/subscribed properties stay excluded. Compare explicit price and distance sorts.
4. Check future, expired, refunded and out-of-market subscriptions, plus personal/organization separation. Confirm they cannot grant priority outside their scope.
5. Check campaign expiry, current/future reservations, exhausted allowances and country pause controls. Verify existing paid campaigns retain their granted duration.
6. Use both themes and larger text in Flutter; check history pagination, retry states and the property-menu entry. On web, check owner access, scheduling and expired-period validation.

`PropertySearchPriorityTest` covers cross-page order, keyword matching, filters, sorts, entitlements, scope, expiry and included boosts with paid purchases disabled. It also runs in the CI MySQL job. Local backend checks use an isolated SQLite memory database. Flutter promotion tests cover entry, eligibility, retry keys, history pagination and larger text. Web schedule tests cover UTC month and plan-period boundaries.
