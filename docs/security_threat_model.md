# Security Threat Model

This document identifies key assets, attack surfaces, threats, and mitigations for the Broker platform.

## 1. Assets & Trust Boundaries
- **User Data**: personal profiles, identification documents, booking history.
- **Listings & Media**: property photos, ownership documents.
- **Credentials & Tokens**: JWT/Sanctum tokens, refresh tokens, OTP codes.
- **Payments & Future Premium Data**: deposit records (future feature).
- **Admin Actions**: approvals, moderation notes.
- **Infrastructure Secrets**: API keys (maps, OTP), database credentials.

Trust boundaries exist between client devices, public APIs, internal services (queues, DB), third-party providers, and admin interfaces.

## 2. Attack Surface Overview
| Surface | Description | Threat Examples |
|---------|-------------|-----------------|
| Mobile App | Flutter client interacting via HTTPS | Reverse engineering, MITM, token theft |
| API Gateway | Laravel HTTP endpoints | Injection, auth bypass, brute force, rate abuse |
| Media Uploads | File ingestion via mobile/admin | Malware uploads, oversized payloads |
| Messaging/Realtime | WebSocket/Pusher channels | Unauthorized conversation access, spam |
| Admin Panel | Laravel Nova/Filament UI | Privilege escalation, session hijack |
| Third-Party APIs | Maps, OTP, storage, notifications | Credential leakage, quota exhaustion |

## 3. Threat Scenarios & Mitigations

### 3.1 Account Takeover
- **Threat**: attackers brute force credentials or intercept OTP codes.
- **Mitigations**:
  - Enforce rate limiting + IP/device fingerprinting on auth endpoints.
  - Require MFA (OTP) with short-lived codes and lockouts after failed attempts.
  - Use push-based verification for high-risk actions (e.g., listing approvals).
  - Store hashed passwords with Argon2id; rotate refresh tokens on sign-in.

### 3.2 API Abuse & Data Exfiltration
- **Threat**: bots scrape listings or exploit insecure endpoints.
- **Mitigations**:
  - Implement API gateway/WAF (Cloudflare/Azure Front Door) with bot filtering and anomaly detection.
  - Require OAuth-style scopes per role; enforce least privilege via Spatie Permission.
  - Monitor unusual query volumes; throttle per IP/user/token.
  - Return only necessary fields (sparse fieldsets) and encrypt sensitive notes.

### 3.3 Media Upload Malware
- **Threat**: malicious documents/images uploaded to backend.
- **Mitigations**:
  - Validate MIME + extension + size before upload; reject unsupported types.
  - Scan files using antivirus service (ClamAV/Lambda AV) before making public.
  - Store media in private buckets; serve via signed URLs with short TTLs.
  - Strip EXIF metadata to prevent geo leaks.

### 3.4 Injection & Deserialization
- **Threat**: SQL injection, command injection, mass assignment.
- **Mitigations**:
  - Use Eloquent parameter binding + query builder; disable mass assignment by default.
  - Centralize request validation; sanitize user input at edges.
  - Run static analysis (Larastan, PHPStan) + security linters on CI.

### 3.5 Messaging Abuse & Spam
- **Threat**: attackers send spam/scams via messaging channel.
- **Mitigations**:
  - Require verified accounts before messaging; rate limit message sends.
  - Content moderation pipeline (keyword filters, ML scoring) to flag suspicious content.
  - Provide reporting tools; blocklist abusive accounts/devices.

### 3.6 Admin Privilege Escalation
- **Threat**: compromised admin account used to approve fraudulent listings.
- **Mitigations**:
  - Enforce SSO/MFA for admins; restrict admin panel to corporate IPs/VPN.
  - Maintain immutable audit logs & alerts for admin role changes.
  - Dual-control approvals for high-value listings.

### 3.7 Supply Chain & Dependency Risks
- **Threat**: vulnerable packages or tampered dependencies.
- **Mitigations**:
  - Lock dependencies with checksums; use Dependabot + Renovate updates.
  - Scan builds with SCA (Snyk, Trivy) and verify Flutter artifacts before release.
  - Use reproducible builds and sign mobile binaries (Play/App Store signing).

### 3.8 Infrastructure Compromise
- **Threat**: unauthorized access to servers, storage, or CI secrets.
- **Mitigations**:
  - Use least-privilege IAM roles; rotate keys regularly.
  - Restrict SSH via bastion + short-lived certificates; prefer managed services (Laravel Vapor/Forge).
  - Encrypt backups; store keys in KMS; audit secret access logs.

## 4. Detection & Response
- Centralized logging (ELK/OpenSearch) with alerting on auth anomalies, rate-limit exceedances, admin actions.
- Use SIEM (Azure Sentinel/Datadog) to correlate signals; define incident runbooks.
- Regular chaos/security drills (credential leak simulation, backup restore, failover test).

## 5. Security Requirements Checklist
- [ ] Threat model reviewed each release cycle.
- [ ] Penetration test conducted pre-launch and annually.
- [ ] All secrets stored in managed secret vault; no plaintext in repos/CI logs.
- [ ] Dependency updates triaged weekly; critical CVEs patched within 24h.
- [ ] Device and session management for users (session revocation, device list).
- [ ] Data retention + deletion policies documented per privacy laws.

Keeping this threat model updated ensures security stays central throughout development.
## Marketplace rollout controls

- Flag updates and grant changes have separate Laravel permissions and
  write-rate limits. Changes and revocations record the authenticated actor.
- Entitlements are resolved in Laravel by active market and owner or
  organization. The client never supplies its own effective limit.
- Enablement and grants do not activate payments. Production checkout,
  refunds, licensed services, rent collection and financial exports need
  separate release gates. For every target country, obtain review of privacy
  and evidence retention, consumer refund terms, provider onboarding and
  settlement, local invoicing and tax, and applicable professional fee sharing.

## AI-era review (December 2026)

Attackers now use AI tools to find and exploit weaknesses quickly and at scale:
they read the shipped app, enumerate every API route, try every ID, write
convincing fake reviews and listings, and spread requests over many addresses.
The review below checked the controls that matter most against that, using the
`flutter-security` skill for the app and the same checks for the Laravel API.

### Fixed

- **AI search prompt injection.** Listing text is written by owners and is sent
  to the model. The system prompt now marks every listing field as untrusted
  data, tells the model to ignore instructions inside it, and forbids claiming a
  listing is verified or endorsed. The model can still only reorder listings
  that matched the database query; reasons and summaries are length-capped.
- **AI search cost abuse.** The endpoint is public. Rankings are cached for 10
  minutes per query and listing version (paging no longer repeats the model
  call), and paid calls are capped per day across all callers
  (`OPENAI_DAILY_SEARCH_LIMIT`, default 500). Over the cap, standard search is
  used.
- **Distributed password guessing.** Login was limited per address only. It is
  now also limited per account: 10 failures lock that account's sign-in for 15
  minutes from any address. Unknown accounts take the same hashing time, so
  response time no longer reveals which accounts exist. Trade-off: someone can
  deliberately lock a known account for 15 minutes.
- **Fake ratings.** Hosts can no longer rate their own lodging, and users can no
  longer rate themselves. Rating, booking, auction, message, profile,
  device-token and staff-invite writes now have per-user rate limits.
- **Vulnerable dependencies.** Composer packages were patched within their
  existing version ranges (Symfony 7.4.27, Media Library 11.25.1 with its
  upload-bypass and file-read fixes, Guzzle 7.19.1, sodium_compat, and the
  dev-only PHPUnit, Pint and PsySH). `composer audit` reports no advisories.
  The web app's axios, follow-redirects and react-router were patched, and
  it moved to zod 4; `npm audit` reports no vulnerabilities.
- **Staff added without consent.** Adding someone to an organization now sends
  an invitation. They get staff access only after accepting it; they can
  decline, and the representative can withdraw it. Open invitations count
  toward the plan's staff limit. Staff who existed before the change were
  marked accepted, so nobody lost access. Independence checks (a reviewer must
  not belong to the organization) still treat pending invitees as affiliated.
- **Push notifications.** Pushes go through Firebase Cloud Messaging from a
  queued job. The service account key lives only on the server (mounted
  read-only; `.gitignore` blocks key files). A phone receives only the pushes
  of the account signed in on it: signing out clears its token, and a new
  sign-in on the same phone removes it from the previous account. The token is
  read when sending, so pushes queued before a sign-out are dropped. Push text
  is the same title and short body as the in-app entry; tapping opens the
  screen through the normal router and server checks.
- **Leftover debug files.** One-off scripts and API response dumps at the API
  root were removed.

### Checked and sound

- No credentials in tracked files or git history; `.env` was never committed.
- The app keeps its token in platform secure storage, refuses non-HTTPS API
  URLs for staging and production, and logs no headers.
- Payment webhooks verify an HMAC signature with a 5-minute window and reject
  replays; MarzPay callbacks are also confirmed with MarzPay before use.
- One-time codes are hashed, expire, and allow 5 attempts; a password reset
  revokes every token. Sanctum tokens expire; CORS uses an explicit allowlist.
- Bookings, inquiries, messages, notifications and organization staff routes
  check the caller owns or manages the record. Uploads accept only
  JPEG/PNG/WebP up to 10 MB and are re-encoded. Verification evidence is
  encrypted at rest, served only to an independent reviewer and audited.
- Debug routes (`/debug-env`, `/v1/diag`, `/debug-upload`, `/fix-images`) are
  registered only when `APP_ENV` is `local` or `testing`.

### Open items

- Ratings do not require a completed stay; any signed-in account can rate a
  lodging once. Kept as is by owner decision (December 2026).
- Public browse endpoints (markets, catalog, properties, lodgings, availability,
  ratings, auctions) now share the `browse` rate limit: 240 requests a minute
  per signed-in account, 600 a minute per IP address for guests, because mobile
  carriers put many customers behind one address. Tune with
  `BROWSE_PER_MINUTE_USER` and `BROWSE_PER_MINUTE_GUEST`. The promoted list
  and AI search keep their own stricter limits. Applied December 2026.
- Locally, photo-processing tests need the PHP GD extension
  (`php -d extension=gd vendor/bin/phpunit`).

## OWASP Top 10:2025 audit (December 2026)

Method: the `laravel-owasp-security` skill. Every route was mapped with its
middleware; each lead was traced to an actor, an input, the control that should
stop them, the boundary crossed and the result, then proved with a feature test
before fixing. Live checks were read-only and touched no user data.

### Confirmed and fixed

- **HIGH: public reviews leaked reviewers' contact details.** `GET /ratings` is
  open to guests and returned each reviewer's full account: email, phone, roles,
  status, private metadata, bio and last sign-in. Any lodging's or user's reviews
  could be paged to harvest contact details. Reviews now show only the
  reviewer's name, avatar, role and account dates, the fields the released phone
  app needs. Proof: `tests/Feature/Security/RatingPrivacyTest.php`.
- **MEDIUM: hidden lodgings still took bookings.** Booking creation never
  checked that the lodging was approved and switched on, so anyone who kept a
  lodging's ID could book it while it awaited approval or after it was rejected,
  and each request notified the host. `Lodging::acceptsGuests()` is now the one
  rule for booking, saving, viewing and availability. Proof:
  `tests/Feature/Security/HiddenLodgingBookingTest.php`.
- **Browser sessions signed out after one request.** Sanctum 4.2 compared the
  session password hash with a value Laravel now stores as an HMAC, so every
  browser session ended on the next request. Sanctum was updated to 4.5.

### Checked and sound

- `composer audit` and `npm audit` report no known vulnerabilities.
- Live staging: debug routes and Boost's route return 404, errors show no stack
  traces, HSTS and the other security headers are set, CORS refuses foreign
  origins, and session cookies are `secure`, `httponly` and `samesite=lax`.
- Every route that takes an ID either checks ownership in the controller, its
  form request, a policy or the service it calls. Admin routes need both an
  administrator role and a permission.
- Webhook signatures, ownership checks and super-admin checks run in the form
  request's `authorize()`, before input is validated.
- Raw SQL uses bindings; no query column or sort comes from input. No server
  request uses a user-supplied URL. No log line writes request data or secrets.
  No model write takes raw request input.
- Private broadcasts (chat messages) go to per-user channels that check the
  user; auction broadcasts carry no bidder identity.
- Registration can only choose public roles. The `url` rule rejects
  `javascript:`, `data:` and `vbscript:` links, and the web app renders no raw
  HTML.

### Hardening

Applied (December 2026):

- Video and virtual-tour links accept only `http` and `https` addresses
  (`ftp://` and `ssh://` were accepted before). Test:
  `tests/Feature/Security/ListingLinkSchemeTest.php`.
- A host's view of a booking shows the guest's name and email, which the host
  screen uses, but no longer the phone number, permissions, registration
  metadata, bio or sign-in times. Test:
  `tests/Feature/Security/BookingGuestPrivacyTest.php`.
- nginx should send `server_tokens off;` so it stops announcing its version.
  This is a server setting, applied on the host.
- Security logging and alerts (A09). `App\Services\SecurityMonitor` writes
  security events to `storage/logs/security-YYYY-MM-DD.log` (kept 90 days,
  `SECURITY_LOG_DAYS`) with the account id, address, route and request id, and
  never passwords, tokens, codes or the typed sign-in name (a keyed fingerprint
  links attempts on one account). Events: failed sign-ins, account locks,
  password resets, 403 and 429 responses, badly signed payment webhooks, admin
  roles granted or removed, and account status changes by admins.
  - Super admins get an in-app and push alert when an event spikes within 10
    minutes (thresholds in `config/security.php`), at most once an hour per
    event, and every time an admin role is granted.
  - `security:digest` sends super admins a summary of the last 24 hours at
    07:00 Kampala time, only when something happened.
  - Counts live in the cache, so clearing the cache empties that day's summary;
    the log file is unaffected. Tests:
    `tests/Feature/Security/SecurityMonitoringTest.php`.

Left as is:

- Forgot-password returns 404 for an unknown account. Registration must reject
  duplicate emails and phone numbers, which reveals the same thing, so changing
  only this endpoint would hide nothing.

## Penetration test (December 2026)

Method: attacks written as tests against an in-memory database. No hosted
environment was touched. Proof for each fix:
`tests/Feature/Security/AttackRegressionTest.php`.

### Fixed

- **Password reset codes could be guessed.** Each code allowed 5 guesses, but a
  new code reset the count. Each address and purpose now allows 5 codes an hour
  and 20 wrong guesses a day from any network. Trade-off: someone can
  deliberately use up a person's limits and block their reset for up to a day.
- **Messages could add links and images to our emails.** Text people typed was
  read as Markdown. It is now escaped in every Markdown email.
- **Auctions could be manipulated.** An auction now stores its own currency. Its
  owner cannot change, pause or delete the property, or touch its photos and
  rooms, while it is live. A bid may be at most ten times the starting price,
  the listing price or the next bid over other bidders, whichever is highest.
- **Photos could keep hidden GPS data.** Every photo is now re-encoded.
- **Unbounded requests.** Availability ranges stop at 731 days, inquiry,
  favourite and interested-buyer pages at 100 rows and free-form metadata at
  16 KB. Host and owner routes are rate limited per account.
- **Owners could pin a listing first** with a future `published_at`. They can no
  longer set it, and a migration repairs dates already in the future.
- **Administrators needed only a password.** Admins and super admins now also
  enter a code emailed to them. Only someone with the password can request or use
  up these codes, and wrong codes are logged and alert super admins. Trade-off:
  it depends on email, so whoever controls an administrator's mailbox passes this
  step. If email delivery breaks, set `ADMIN_LOGIN_CODE=false` until it works.
  They may trust a device for 7 days after entering a correct code. It then
  needs only the password. The server keeps a hash of the device's secret; phones
  keep it in secure storage and browsers in a cookie scripts cannot read.
  Changing the account's password, email or status cancels every trusted device,
  which is the step to take when one is lost. Each new one is logged.
- **Sign-in guesses were counted per spelling.** An account's email and phone now
  share one limit of 10 wrong passwords in 15 minutes.
- **Approved listings could be rewritten unnoticed.** Staff are told when a
  listing they approved changes its title, description, type, place, links or
  photos, or its price at least doubles or halves. The listing stays public, and
  the moderation log keeps the old and new values. Automatically published
  properties are not reported, because their owner was reviewed, not the listing.
- **Booking chat sent commission and staff notes to guests.** It now sends only
  named booking and lodging fields.
- **A list as a rating id caused a server error.** It is now refused.
- **Web pages could be framed by other sites.** `web_app/nginx.conf` now sends a
  content security policy and related headers. A server that uses its own nginx
  configuration needs the same `add_header` lines.
- **Dependencies** with published vulnerabilities were updated.
- A faked `X-Forwarded-For` header does not avoid the rate limits, because the
  API trusts no proxy. A test keeps it that way.
- **Accounts working together could push up a price anonymously.** Only people
  whose identity staff approved, under the name they use now, can bid. This does
  not stop two verified people from cooperating, but it makes them traceable.
  Bids placed before this rule stay valid. Tests:
  `tests/Feature/AuctionFlowTest.php`.

### Bookings saved on the phone

The phone app keeps up to 20 of the signed-in guest's own trips in the phone's
encrypted storage, so an address and dates can be read without a connection. The
API still sends `no-store`; this copy is a deliberate exception. It leaves out
the guest's email and never includes a host's reservations. Signing out or an
expired session deletes it.

An offline phone cannot learn that its session was ended from another device.
Saved trips therefore need the phone's fingerprint, face or PIN each time the app
is opened or returned to, and are not shown after 30 days without a refresh. A
phone without a screen lock cannot show them.

Remaining: someone who knows the phone's PIN can read saved trips until they
expire (or longer by setting the clock back), and a booking already loaded from the server stays on screen, or in the
running app, as with any open page. Tests:
`mobile_app/broker_app/test/features/bookings/booking_offline_test.dart`.

## Release check (29 December 2026)

- `egulias/email-validator` (two high-rated advisories), `league/commonmark`, `nesbot/carbon` and `nette/utils` were updated within their version ranges.
- An unexpected sign-in error logged the database message, which can quote account details. It now logs only the kind of error and where it happened.
- Unapproved policy pages are not shown, and agreement to them is neither asked for nor recorded.
- `php artisan production:check` tests a server's setup without printing secrets.
