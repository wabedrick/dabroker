# API Contract Outline

High-level endpoint map to guide backend-first development and unblock Flutter integration. Detailed OpenAPI specs will extend these modules.

## 1. Auth & Identity (REQ-001)
| Endpoint | Method | Description | Notes |
|----------|--------|-------------|-------|
| `/api/v1/auth/register` | POST | Register buyer/seller/host/professional with email/phone, password, OTP challenge | Validate phone/email uniqueness, queue OTP delivery |
| `/api/v1/auth/verify-otp` | POST | Confirm OTP for registration or sensitive action | Include attempt throttling |
| `/api/v1/auth/login` | POST | Issue Sanctum/JWT tokens; return user roles + permissions | Support email/password + phone/password |
| `/api/v1/auth/logout` | POST | Revoke tokens | Logout all sessions optionally |
| `/api/v1/auth/password/forgot` | POST | Send reset token/OTP | |
| `/api/v1/auth/password/reset` | POST | Complete reset | |
| `/api/v1/profile` | GET/PUT | View/update profile + KYC docs | File uploads handled via media library |
| `/api/v1/profile/photo` | POST/DELETE | Replace or remove your own profile photo | Multipart `file` (JPEG, PNG or WebP, up to 10 MB); stored as one WebP of at most 640 px without hidden data; both return the updated user in `data` |

## 2. Properties (REQ-002, REQ-003, REQ-005)
| Endpoint | Method | Description |
|----------|--------|-------------|
| `/api/v1/properties` | GET | Paginated search with filters (type, price, location, age, keyword) + map bounding-box support |
| `/api/v1/properties/{id}` | GET | Property detail with media, owner info, approvals |
| `/api/v1/properties` | POST | Create property listing (owner role) -> pending approval |
| `/api/v1/properties/{id}` | PUT/PATCH | Update pending/approved listings respecting workflow |
| `/api/v1/properties/{id}` | DELETE | Soft delete listing |
| `/api/v1/properties/{id}/favorite` | POST/DELETE | Save/unsave listing |
| `/api/v1/properties/{id}/share` | POST | Generate shareable deep link |
| `/api/v1/properties/{id}/contact` | POST | Initiate message thread with owner |

## 3. Professionals & Consultations (REQ-004)
| Endpoint | Method | Description |
|----------|--------|-------------|
| `/api/v1/professionals` | GET | Directory search (type, location, rating) |
| `/api/v1/professionals/{id}` | GET | Profile details, certifications |
| `/api/v1/professionals/{id}/consultations` | POST | Request consultation slot |
| `/api/v1/consultations/{id}` | PATCH | Update status (confirmed, completed, cancelled) |

## 4. Lodging & Booking (REQ-006, REQ-007, REQ-008)
| Endpoint | Method | Description |
|----------|--------|-------------|
| `/api/v1/lodgings` | GET | Search by GPS, type, price, amenities, availability window |
| `/api/v1/lodgings/{id}` | GET | Detail view (policies, media, availability) |
| `/api/v1/lodgings` | POST | Host submits facility for approval |
| `/api/v1/lodgings/{id}/availability` | PUT | Manage calendar slots |
| `/api/v1/bookings` | POST | Create booking (validate availability, hold slot) |
| `/api/v1/bookings/{id}` | GET | Booking detail |
| `/api/v1/bookings/{id}` | PATCH | Update/cancel booking |
| `/api/v1/bookings/{id}/reviews` | POST | Submit rating + review |

## 5. Messaging & Notifications (REQ-009)
| Endpoint | Method | Description |
|----------|--------|-------------|
| `/api/v1/conversations` | GET | List user conversations |
| `/api/v1/conversations/{id}/messages` | GET | Paginated messages |
| `/api/v1/conversations/{id}/messages` | POST | Send message (text/media) |
| `/api/v1/notifications/register-device` | POST | Register FCM token |
| `/api/v1/notifications/preferences` | PUT | Opt-in/out of channels |

## 6. Admin Panel APIs (REQ-010)
| Endpoint | Method | Description |
|----------|--------|-------------|
| `/api/v1/admin/users` | GET | Filter users by role/status |
| `/api/v1/admin/users/{id}/verify` | POST | Approve identity/role |
| `/api/v1/admin/listings` | GET | Moderation queue |
| `/api/v1/admin/listings/{id}/approve` | POST | Approve/reject listing with reason |
| `/api/v1/admin/reports/kpis` | GET | Analytics summary |
| `/api/v1/admin/audit-log` | GET | Activity logs |

## 7. System & Utility
- `/api/v1/health` – liveness
- `/api/v1/ready` – readiness (DB/cache/external services)
- `/api/v1/config` – fetch feature flags, supported filters for mobile bootstrapping

## 8. Standards
- All endpoints versioned under `/api/v1/` with JSON:API-like envelope `{ data, meta, links }`.
- Auth via Sanctum token header `Authorization: Bearer {token}`.
- Pagination: cursor-based (`page[cursor]`) for feeds; fallback to `page[number]` where needed.
- Errors follow RFC 7807 (Problem Details) with trace IDs for correlation.

## 9. Next Steps
1. Convert outline into full OpenAPI spec (Stoplight/Swagger) with schemas.
2. Align with Flutter team to confirm payloads, field naming, and error handling.
3. Implement module-by-module starting with Auth + Properties per roadmap.
# Owner-to-customer marketplace API

These endpoints extend Laravel `/api/v1`. Public catalogue reads work
without a token. Owner and reviewer operations use the existing Sanctum
bearer or browser session.

| Method and path | Contract |
| --- | --- |
| GET `/marketplace/catalog/{country}` | Returns the active country's currency, precision and offers. Monetary values are integer minor units. `checkout_available` is false. |
| GET `/marketplace/payments` | Paginated account-owned payment intent history. Provider references and idempotency keys are private. |
| GET `/admin/marketplace/feature-flags` | Returns global and market overrides, market names, and defaults. Requires `marketplace.manage_rollout`. |
| PUT `/admin/marketplace/feature-flags/{scope}/{feature}` | Set `enabled` to `true`, `false`, or `null` to inherit. Scope is `global` or an existing country code. Requires `marketplace.manage_rollout`. |
| GET/POST `/admin/marketplace/listing-allowances` | List or create temporary allowances. POST accepts `country_code`, exactly one of `user_id` and `organization_id`, `listing_limit`, and ISO timestamps `starts_at` and `ends_at`. Requires `marketplace.manage_entitlements`. |
| DELETE `/admin/marketplace/listing-allowances/{id}` | Revoke the grant identified by public UUID. Returns 204 for a repeated revocation. Requires `marketplace.manage_entitlements`. |
| POST `/marketplace/owner-capabilities` | Authenticated account opts into `seller` or `host` without losing seeker capabilities. |
| POST `/marketplace/contact/send` | Send an OTP to the account's current `phone` or `email` using the `channel` field. |
| POST `/marketplace/contact/verify` | Accepts `channel` and six-digit `code`. Proof applies to the current contact value. |
| GET/POST `/marketplace/verifications` | List your recent cases or submit multipart `kind`, `subject` UUID where applicable, `consent` and `documents[]`. Kinds are identity, property, lodging, organization and authorization. Authorization additionally takes `employee_id`. API evidence accepts JPEG, PNG and PDF, up to four files of 5 MiB each. |
| GET/POST `/marketplace/organizations` | List associated organizations or register a legal name for review. |
| POST `/marketplace/organizations/{id}/members` | The organization representative adds an employee using `user_id`. This requires a separate authorization review before listing. |
| DELETE `/marketplace/organizations/{id}/members/{userId}` | The representative revokes membership and future organization management access. |
| POST `/properties/{id}/reports` | Free report with `reason` and optional `details`. Repeated reports from the same account for the same property are deduplicated. |
| GET `/admin/marketplace/verifications` | Paginated reviewer queue with optional `status` filter and possible duplicate addresses. |
| PATCH `/admin/marketplace/verifications/{id}` | Reviewer sets `status` and, when needed, `reason`. Approving ownership also requires `location_confirmed: true`. |
| GET `/admin/marketplace/verifications/{id}/documents/{evidence}` | Audited reviewer-only attachment download. |
| GET `/admin/marketplace/reports` | Reviewer queue for fraud and duplicate reports. |
| PATCH `/admin/marketplace/reports/{id}` | Reviewer sets `status` and provides a resolution for resolved or dismissed reports. |
| PUT `/admin/marketplace/countries/{country}` | Settings administrator creates or updates an ISO country, denomination and availability. |
| PUT `/admin/marketplace/countries/{country}/offers/{code}` | Settings administrator manages offer prices and terms. |

Property and lodging creation accept an optional `organization` public UUID.
The response identifies the organization as `owning_organization` when
applicable. A listing approval that lacks required proof returns HTTP 422
with details under `errors.verification`. Booking responses include a
`price_currency` snapshot for new records. Hosts see captured commission
terms where available. Previously created bookings retain their original
values and may lack these fields.

Catalogues for active markets return `configured_features` as a Boolean map.
The map describes rollout settings. Checkout integrations must use the
separate `checkout_available` field, which is currently false.

## Ownership evidence and public verification

Paths below are relative to `/api/v1`. Apply the additive migration
`2026_12_03_000001_create_marketplace_evidence_requirements` before serving these routes.

| Method and path | Access and behavior |
| --- | --- |
| PUT `/admin/marketplace/countries/{country}/ownership-requirements` | Requires `admin.manage_settings`. Send `kind` (property or lodging), `listing_type`, `minimum_documents` (1–4), and `instructions`. The country, kind and listing type identify the rule. Changes record the administrator and previous values in the moderation log. |
| GET `/marketplace/ownership-requirements/{kind}/{subject}` | The listing manager supplies a property or lodging public UUID. The response contains `data.minimum_documents`, `data.maximum_documents` and `data.instructions`. Laravel resolves the market from the stored listing. An exact type takes precedence over the country's `*` rule. The default minimum is one document. |
| POST `/marketplace/verifications` | The existing multipart endpoint enforces the applicable minimum for new ownership submissions. Accepted submissions return HTTP 201 with a pending case. Insufficient evidence returns HTTP 422. |
| GET `/marketplace/organizations/{id}/members` | The organization's representative can page through active members. Each row contains the account ID and name. |

Property and lodging detail responses expose `identity_checks.identity_verified` for
the listing manager, `identity_checks.organization_verified` for the owning organization,
and `ownership_evidence_reviewed` for the specific listing. These checks expire.
A physical visit requires separate evidence. Identity checks contain no private documents.

Owners can pause an approved property with an availability-only PATCH to
`/owner/properties/{id}`. Reactivating an approved property or lodging checks
current publication eligibility. An unsuccessful eligibility check returns HTTP 422
and leaves the listing offline.

Auction creation requires an approved, available property and current authorization
for its assigned organization manager. Paused properties are excluded from public
auction results. Auction detail and bid requests return HTTP 404 while the
property is unavailable. The scheduler skips activation during a pause.

An independent reviewer approving an ownership case can optionally include
`inspected_on` (YYYY-MM-DD) and `inspection_document` (the public UUID of
the site visit report attached to this case). Both fields are required
together. The visit date must be today or earlier. Apply migration
`2026_12_03_000002_add_inspection_to_marketplace_verifications` first.
Listing details expose only `identity_checks.physically_inspected`. A current
ownership approval for the same listing fingerprint and a visit within the
configured validity period are required. Existing approvals default to false.

At the evidence retention deadline, case summaries omit document identifiers,
downloads return HTTP 404, and approval or transfer into review returns HTTP 409.
The daily maintenance command purges the stored files and their evidence rows.
The case, approval history and access audit survive the purge.

## Free property viewing requests

The property detail page in Flutter and the web app uses the existing
authenticated owner conversation for viewing requests. On the web, select
**Contact Owner**, choose **Request a free viewing**, enter the preferred
local time and optionally add a note. The client includes the visitor's
time zone in the message sent to `POST /properties/{public_id}/contact`.
The owner can confirm a time by replying in the conversation. Sending a
request creates an enquiry and leaves the appointment awaiting agreement.

For `POST /properties/{public_id}/contact`, omit `contact_method` or send
`app` to keep the conversation in DaBroker. The enquiry response resource
returns a null `contact_value` for app chats, including historical records.
Selecting `phone` or `email` shares the supplied `contact_value` or the
matching contact on the seeker's account. An enquiry, its first message
and its database notification are saved in one transaction.

## Organization access to enquiries and bookings

An assigned manager of an organization listing needs current organization
approval and representative or approved employee authorization to access its
enquiries and bookings. Inbox lists, enquiry counters, booking lists and host
detail requests apply that rule. A former manager receives HTTP 403 on direct
access. Queued reply notifications and chat broadcasts recheck authorization
before sending to the manager.

Seekers and guests retain read access to their own conversations. Starting
a new property enquiry, sending a reply to an unavailable manager or booking
an organization lodging without an authorized host returns HTTP 409.
Existing conversations and bookings remain available for historical review.

## Marketplace accounts and legacy transition

Registration accepts `buyer`, `seller`, `host` and `professional`.
Seller covers property owners, landlords and landowners. An authenticated
account can POST `{"capability":"seller"}` to `/marketplace/owner-capabilities`.
The other accepted capability values are `host` and `professional`. Success returns HTTP 204. The account
keeps its seeker capability and existing roles. Professional credentials
require separate review. Companies and developers use organization records;
employees require approved membership authorization for their organization.

Before rollout, apply `2026_12_03_000003_track_legacy_listing_managers`.
It marks accounts identified by either their historical preferred role or an
assigned broker, traditional broker or agent role. Run
`php artisan marketplace:audit-legacy-brokers` to list accounts still
awaiting role transition. Existing accounts, listing records and approvals
are retained.

An administrator with user-management access reviews the account and updates
its roles via `PATCH /admin/users/{id}`. Removing historical roles and selecting
a marketplace role replaces a historical preferred role automatically. Adding
a new historical role returns HTTP 422. The account can submit evidence using
the existing verification workflow. A separate reviewer approves identity,
listing-specific ownership and, when applicable, the organization and employee
authorization. Publication and reactivation require those approvals even when
general verification enforcement is relaxed. Historical role holders cannot
create new listings until their roles are transitioned.

## Fraud investigation and document access audits

Report decisions require `admin.verify_users` and an independent reviewer.
The reporter, listing manager, organization representative and active staff
receive HTTP 403 when attempting to decide that report. Closing a report
requires a resolution. Completed report decisions reject subsequent edits
with HTTP 409. The moderation log records the report UUID, decision, reviewer
and resolution, allowing separate reports on the same property to be traced.

Successful evidence downloads record the document UUID in the moderation
entry's `meta.document_id`. File contents and storage paths are excluded
from this audit metadata.

Evidence rules also accept an optional `accepted_evidence` array of up to
20 distinct labels, each up to 120 characters. The administrator can describe
formal documents and locally accepted alternatives. Flutter displays these
options with the submission instructions. Omitting the array preserves an
existing configuration. An empty array clears it. Apply
`2026_12_03_000004_add_accepted_evidence` before using this field.

Duplicate candidates include listings in the same country within 0.0002
degrees of latitude and longitude, as well as matching addresses. These
candidates require manual investigation because multiple valid units may
share a location.

Administrators can open `/admin/property-reports` from Marketplace verification
to review the report queue, save investigation notes while under review,
and record a resolution or dismissal. Each saved note is retained in the
moderation history. Evidence cleanup continues after an individual storage
exception, retains that evidence row for retry, and returns a failing exit
status so the scheduler can report the failure. Failure logs include document
identifiers and exception types.

The authenticated `GET /marketplace/verifications` response also contains
`evidence_policy: {version: "v1", retention_days: 365}` alongside `data` and
`contact_verified`. Values come from server configuration. New clients send
`consent_version` with evidence uploads. A stale version returns 422 with a
`consent_version` validation error; reload the policy and request fresh consent.
Omission is accepted only while the configured policy remains `v1` for legacy
client compatibility. The accepted version is stored on the verification case.

`GET /host/lodgings/{public_id}` returns a `data` lodging resource, including
pending listings, room types and gallery media, for its host only. Organization
hosts also need current organization authorization. Unauthenticated requests
receive 401, other hosts and revoked employees 403. Inventory lists exclude
organization listings that the former employee can no longer manage.

Host lodging writes use `title`, `description`, `price_per_night`, `currency`,
`max_guests`, `total_rooms`, `type`, `city` and `country`. Supported types include
hotel, guest_house, lodge, resort, hostel, villa, cabin, apartment, campsite and
bnb. Upload each photo under `file` to the media endpoint; room writes use
`name`, `price`, `currency` and `capacity` through the room endpoint. A listing
write does not save a nested gallery or nested room array. New listings remain
pending until approved. Empty `amenities: []` clears the existing selection.

## Subscription trials and history

Apply `2026_12_04_000001_create_marketplace_subscriptions` before using these
authenticated routes. All operate on the current user's personal account.

- `GET /marketplace/subscriptions`: paginated history (`data`, `current_page`,
  `last_page`), with public UUID, plan snapshot, zero trial price, currency,
  terms, status, access dates and cancellation timestamp. Internal IDs are hidden.
- `POST /marketplace/subscriptions/trial`: `{ "country": "UG", "plan": "owner-plus" }`.
  Returns 201 `{data: subscription}`. An active market, enabled subscription
  purchase flag and positive `terms.trial_days` are required. Disabled offers,
  absent markets, repeated trials or existing access cannot start another trial.
  Client-supplied payment/activation fields are ignored. A trial creates no charge.
- `POST /marketplace/subscriptions/{public_id}/cancel`: returns the updated
  subscription; repeated cancellation is safe. Other accounts receive 403.
  `cancelled_at` records the decision; access lasts through `grace_ends_at`.

Run the Laravel scheduler for hourly expiry status updates. Entitlements check
dates independently of that command. Trial periods have no extra grace days.
These endpoints cannot create a paid subscription or confirm payment.

## Subscription-included property boosts

Apply `2026_12_04_000002_create_listing_promotions`. Authenticated owners can
reserve a standard boost with
`POST /marketplace/properties/{public_id}/included-boost`, body
`{ "idempotency_key": "UUID", "starts_at": "optional ISO-8601 timestamp" }`.
Returns 201 `{data: promotion}` or 200 for an identical replay. Reusing a key
for another property or start time returns 409. Keep the same key and schedule
when retrying a timeout. No payment or paid purchase is initiated.

Requirements: approved/available personally owned listing, current verification
where required, active owner and market, enabled `paid_property_promotions`,
an entitled subscription still within its original period, and remaining
`monthly_boosts`. The active `quick-boost` package supplies the snapshotted
duration and must use search placement. Organization subscriptions and paid
package purchases are not implemented by this route.

Allowances reset each UTC calendar month and count reservations across the
account's subscriptions in the same market. Schedule within that month and end
within the subscription period. Reservations consume one allowance immediately;
overlapping reservations are rejected. Unused allowances do not roll over.

`GET /marketplace/promotions?property={optional UUID}` returns paginated current
user history with scheduled/active/expired time-window states and public listing
identifiers. An active window does not override listing safety or eligibility.
Expiry is derived from dates and does not depend on a scheduled job.

Search applies existing filters first and reorders only that result page, with
at most one sponsored position for every four returned results. Selected slots
carry `metadata.promotion_label: "Sponsored"`; all others have null. This value
is generated by the server and overrides submitted metadata. Small pages of
fewer than four listings receive no sponsored placement. No extra listing is
inserted and no result count changes. Featured/homepage placements now use the
separate `/properties/promoted` endpoint documented in [the billing guide](phase2_billing_guide.md).
Disabling purchases preserves reserved benefits; withdrawing a
listing, losing eligibility or disabling its market suppresses placement.

Promotion history includes integer `impressions`, `views` and `enquiries`.
Impressions count sponsored result entries delivered by the API; views count
detail requests while a promotion is active; enquiries count successfully
created contacts during that period. Owner activity is excluded. These totals
are not unique visitors, rendered-screen measurements or attributed advertising
conversions; repeated requests may count again. Counters update atomically,
stop when the promotion expires or loses eligibility, and store no new visitor
identifiers. They do not affect pricing or consume additional allowances.
