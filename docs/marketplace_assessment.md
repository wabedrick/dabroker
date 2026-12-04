# DaBroker marketplace assessment

Assessment of the local working tree on 3 December 2026. Git reported branch
`main`, 68 modified paths, 17 untracked entries and an empty index at the
start of this pass. The inventory includes work awaiting the owner's commit.
It describes the source tree. Production migration and rollout state require
separate verification.

## Existing implementation and gaps

| Area | Reusable implementation | Work outstanding |
| --- | --- | --- |
| Accounts and authorization | Laravel 12 in `backend/api`, Sanctum tokens, Spatie roles and permissions, `EnsureActiveAccount`, `PropertyPolicy`, organization membership and `RequireOrganizationListingAuthorization`. Buyer, seller, host and professional capabilities coexist. Admin and super admin have separate permission sets. | Confirm the staff reassignment policy and rehearse the legacy broker transition against staging data. |
| Property and communication | Property, Room, PropertyFavorite, PropertyInquiry and PropertyInquiryMessage models. Browse, owner, approval, inquiry, messaging and report controllers under `/api/v1`. Flutter includes search, detail, map, comparison, owner inventory, viewing requests and chat. | The initial inquiry wrote its conversation and message separately. Its default app contact method copied the seeker's account email or phone into the owner's notification. Address both in the next trust increment. |
| Verification | The December verification migrations cover organizations, evidence, contact proofs, evidence requirements and inspection records. The verification service checks expiry, subject fingerprints and organization authorization. Admin review and encrypted private documents share existing moderation logs. Flutter verification and organization screens use the same API as the web admin. | Rehearse the deployed storage driver's permissions, retention, decryption and scheduler with synthetic documents. |
| Pricing and entitlements | Country catalogue, offers, feature flags, temporary listing allowances and the Uganda seeder. MarketplaceRollout, MarketplaceEntitlements and OwnerListingLimit enforce current controls. Admin routes separate rollout, entitlement and settings permissions. Flutter has a marketplace catalogue. | Subscription billing periods, renewals, grace periods, upgrades, cancellations, purchased promotions and tracking require implementation. |
| Payments | MarketplacePaymentIntent and MarketplacePaymentService implement booking intent preparation and reconciliation behind a gateway contract. Authenticated payment history exists. | Live adapters, store purchase verification, signed notifications, partial refunds, settlement and invoice workflows require implementation and provider testing. |
| Accommodation | Lodging, LodgingRoom, LodgingAvailability and Booking. BookingInventory, BookingQuoteService and BookingStatusService cover inventory, price and commission snapshots and locked confirmation. Flutter has guest and host booking screens. | MySQL simultaneous confirmation requires Linux PHP with pcntl and isolated MySQL. Earned commission, refunds and settlement reporting remain separate from quotes. |
| Notifications | Database notifications for new enquiries and bookings, reply and booking status notifications, preferences, counters and device tokens. Flutter includes notifications and chat. | Matching-property alerts, subscription expiry and landlord reminders need their own triggers and coverage. |
| Management and other services | Existing property rooms and accommodation rooms serve different inventories. The professional role still exists. The July 2026 migration retired professional and consultation tables. | Add tenant and tenancy records with landlord isolation. Review historical professional data before introducing replacement schema. Advertising and optional service booking remain later phases. |

## Implementation sequence and configuration

1. Finish foundation and trust. Protect in-app contact data, make the first
   message atomic, then validate private evidence storage and the additive
   migrations in staging. This local increment needs no schema or package change.
2. Extend the existing country offers, entitlements and payment intents for
   subscriptions and boosts. Verify digital purchases on the backend before
   enabling checkout. Keep country rollout and purchase enforcement independent.
3. Exercise accommodation inventory on MySQL and build refund, earned
   commission and settlement records from the captured booking terms.
4. Add landlord-scoped units, tenants, leases, offline rent records and
   maintenance. Configure jobs and a scheduler for reminders.
5. Restore verified professional services through additive migrations, then
   introduce optional property services, approved advertising and country rollout.

Reuse Flutter Riverpod, Dio and Retrofit; Laravel's queues, scheduler,
notification channels and Flysystem; and existing API routes and web admin.
Staging needs private storage shared by the API and scheduler, retained
Laravel encryption keys, configured OTP and mail delivery, and an isolated
MySQL database. Provider credentials and storefront product configuration
belong to later sandbox integration. Live collection requires separate approval.

See the [implementation roadmap](implementation_roadmap.md), [API contract](api_contract_outline.md)
and [environment reference](env_reference.md) for operational details.
