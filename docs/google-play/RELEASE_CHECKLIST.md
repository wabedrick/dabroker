# Release checklist

**DaBroker is not ready for release.** Every item under "Must be done" has to be ticked first. Ticked items were checked by 30 December 2026.

## Must be done

### Owner's decisions

- [x] Production domain: `dabroker.app`
- [x] The companies that host the server, store files and send email: DigitalOcean, Porkbun, Brevo
- [x] Support email address: `support@dabroker.app`
- [x] Policy text, version `2026-12-30`, approved by the owner for now
- [ ] Policy text read by a lawyer (advised)
- [ ] Registration with Uganda's Personal Data Protection Office checked
- [ ] At least two moderators chosen and made administrators ([MODERATION.md](MODERATION.md))

### Server ([DEPLOYMENT.md](DEPLOYMENT.md))

- [x] DNS and certificate for `dabroker.app`, `www` and `api`
- [x] Production set up beside staging with its own folder, database and settings; `https://api.dabroker.app/ready` answers
- [x] Policy, support and deletion pages open on `dabroker.app`
- [ ] Nightly backup set up, copied elsewhere, and restored once as a test
- [ ] An outside service watches `/ready`
- [ ] `php artisan production:check` shows no `FAIL`
- [ ] All six public pages open on a phone that is not signed in
- [ ] A real email arrives: sign-up, password reset and account deletion
- [ ] Real listings, and none titled "DEMO:"

### App ([RELEASE.md](RELEASE.md))

- [ ] Signing key copied somewhere other than this computer
- [x] Bundle built with the production address, and signed
- [ ] Installed from Play's internal test and tried on a real phone
- [ ] Tried on an Android 15 or 16 phone

### Play Console

- [ ] Developer account open and identity confirmed
- [ ] Reviewer accounts made on the live server ([REVIEWER_ACCESS.md](REVIEWER_ACCESS.md))
- [ ] Data safety form ([DATA_SAFETY.md](DATA_SAFETY.md))
- [ ] Privacy policy and account deletion links
- [ ] Content rating, target audience 18 and over, no ads
- [ ] Store text, icon, banner and at least two real screenshots ([STORE_LISTING.md](STORE_LISTING.md))
- [ ] Closed test finished, if the account needs one ([CLOSED_TESTING.md](CLOSED_TESTING.md))

## Should be done

- [ ] Bundle tried on a phone with 16 KB memory pages
- [ ] Flutterwave tested with test keys before payments are switched on
- [ ] Automatic erasing of money records after 5 years. The first are due in 2031 at the earliest

## Done

- [x] Account deletion in the app and on the web
- [x] Reporting, blocking and staff decisions
- [x] Agreement to terms before posting
- [x] Policy, support and refund pages written, and held back until approved
- [x] Target Android 16 (API 36); 64-bit; libraries aligned for 16 KB
- [x] Only needed permissions, and notifications asked for after sign-in
- [x] No advertising or analytics; no paid digital goods
- [x] Approximate location only; exact pins placed by hand
- [x] Payments, plans and promotions off, on the server and in the app and website
- [x] The operator is named as an independent developer, not a company
- [x] Website: made-up service fee and user counts removed
- [x] Files and steps for a separate production site, HTTPS, backups and a restore test
- [x] Super admins are told about unexpected server errors
- [x] Release holds no developer addresses; demo accounts are refused in production
- [x] Automatic tests pass
- [x] Signed bundle builds, with the existing key

## On release day

1. Release to a small share of people first, such as 10%.
2. Watch Android vitals, the reports queue and the server log for two days.
3. Widen it if nothing serious appears. If something does, halt the release in Play Console and send a fixed version with a higher number. An older version cannot be put back.
