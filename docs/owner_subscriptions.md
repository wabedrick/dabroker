# Owner subscriptions

The owner experience is available in Flutter under **Profile → Owner plans and promotions → My plan and usage**. This increment improves the dashboard and plan comparison; live billing remains unfinished.

## What this increment changes

- Current plan, trial/grace status, paid-period end, access end, cancellation and scheduled next plan.
- Active approved listing usage and the effective allowance, including temporary admin allowances. When enforcement is off the screen explains this and does not offer to pause listings.
- Monthly boost usage, remaining quota and UTC calendar-month reset. Scheduled reservations consume quota. Grace periods grant no new included boosts, matching the existing reservation service.
- Explicit personal/organization scope, organization selection, private paginated subscription history, cancellation confirmation, retry and refresh.
- Plan cards display actual listing/boost/staff allowances, readable UGX monthly pricing and implemented statistics benefits. Boosts are labelled unavailable when promotions are disabled. Unimplemented financial reports, landlord-management tools, branding and support promises are not shown to owners.
- Professional Landlord and Enterprise inherit listing overview and advanced statistics, including older subscription snapshots that omitted these permissions. Existing monetary amounts, dates, raw terms and payment snapshots are not rewritten. Custom plan features remain as configured.
- Advanced statistics work for personal listings or an explicitly selected organization represented by the requesting user. Country and account scopes are enforced by the API.

## Backend contract

`GET /api/v1/marketplace/subscriptions/overview?country=UG` requires an active authenticated account. Optional `organization=UUID` requires that organization's representative. Responses use `Cache-Control: private, no-store`.

`data` includes `country`, `organization`, `current_plan`, `next_plan`, `listings`, `boosts`, `available_features`, `checkout_available` and `purchases_enabled`. Pending, future, expired and refunded subscriptions never become the current entitlement. Future paid periods appear separately. A missing subscription falls back to the active free offer, or explicitly reports an unconfigured plan.

The existing history endpoint accepts optional `country` and `organization` filters. Supplying a country without an organization selects personal history; omitting filters preserves the previous all-account history contract. Payment/subscription history remains private to the purchaser even when the organization overview aggregates shared usage.

`GET /api/v1/owner/statistics` additionally accepts optional `organization=UUID`. The representative must have an entitled organization plan with advanced statistics. Organization subscriptions never grant personal statistics access.

`MarketplaceOffer.available_features` is a derived owner-facing list of implemented benefits. Raw plan terms remain available to administrators and existing feature checks. Fresh Uganda seeds contain implemented benefits; rerunning a seeder is not required for the higher-tier correction.

## Deployment and remaining work

Owner subscriptions now include priority in matching default property searches, with an owner-facing included-boost flow. See [property visibility and promotions](property_promotions.md) for ranking, scope, rollout controls and deployment. Included boosts use existing plan credits; separate paid promotion purchases remain subject to payment readiness.

Deploy the backend before releasing the updated Flutter app: the dashboard requires the new overview endpoint. No migration or database reseeding is needed. Rebuild the app after deploying backend code using the established release process.

Subscription purchases, additional paid promotion purchases and listing enforcement retain their existing rollout/payment controls. Included boost reservations are now enabled separately for eligible subscriptions. This adds no live payment provider, automatic charging, new prices or trial durations. Production collection still needs a verified real payment integration and payment-provider validation. Existing properties are never silently removed or paused by viewing the dashboard or by expiry.

## Testing

1. As an owner without a subscription, check Free Owner, personal listing usage and the disabled-enforcement message.
2. In an isolated test environment, test current, pending, future, trial, cancelled, grace, expired and refunded subscriptions. Confirm the current plan and statistics access follow the dates and status.
3. Confirm a legacy Professional Landlord or Enterprise subscription grants statistics without changing its stored payment terms.
4. Select a represented organization, check its shared listings/boosts/statistics, then switch back to personal scope. Another account must receive 403 for that organization.
5. Reserve an included boost in a test environment; confirm current-month usage includes scheduled reservations and excludes separate accounts and previous months.
6. Confirm cancellation asks first, refreshes the overview and history, and preserves existing access. Check pagination and retry states.
7. Compare plans and confirm there are no unfinished benefit promises or live payment buttons.

Regression tests: `php vendor/bin/phpunit` (GD/WebP enabled), and `flutter test test/features/marketplace`.

Validation for this increment: 249 backend tests passed, 1 MySQL-only test skipped (1667 assertions); all 22 marketplace Flutter tests passed. Analysis of changed Dart files reported only the existing SDK Material import deprecations. MySQL concurrency and live payment-provider integration remain unverified.
