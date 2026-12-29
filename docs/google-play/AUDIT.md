# Google Play readiness audit

Audited 29 December 2026, on branch `google-play-readiness`, for app `com.dabroker.app` 1.0.0 (1).

Statuses: **PASS** (checked in code or by a test named below), **PARTIAL**, **FAIL**, **NOT APPLICABLE**, **MANUAL VERIFICATION REQUIRED** (only the owner, Play Console, a real phone or the live server can settle it).

"Before" is what the audit found. "Now" is the state of this branch. Nothing here is live until the server is updated and the public pages are checked.

## Summary

| # | Requirement | Before | Now | Priority |
|---|---|---|---|---|
| 1 | Delete an account in the app | FAIL | PASS | Critical |
| 2 | Delete an account on the web | FAIL | PARTIAL: built, not live | Critical |
| 3 | Agree to terms before posting | FAIL | PASS | Critical |
| 4 | Report content and people | PARTIAL: properties only | PASS | Critical |
| 5 | Block people | FAIL | PASS | Critical |
| 6 | Moderation that works day to day | PARTIAL | PARTIAL: tools built, people needed | Critical |
| 7 | Policy and help pages, in the app and public | FAIL | PARTIAL: built, held back until the owner approves | Critical |
| 8 | Data safety form | FAIL | MANUAL VERIFICATION REQUIRED | Critical |
| 9 | Production server address in the release | FAIL | FAIL: owner decision | Critical |
| 10 | Release signing and app bundle | PARTIAL | MANUAL VERIFICATION REQUIRED | Critical |
| 11 | Target API level | PASS | PASS | High |
| 12 | 16 KB memory pages | not checked | PASS | High |
| 13 | Location permission | PARTIAL | MANUAL VERIFICATION REQUIRED | High |
| 14 | Other permissions | PARTIAL | PASS | Medium |
| 15 | Payments | PASS | PASS | High |
| 16 | Honest content | FAIL on the website | PARTIAL | High |
| 17 | Data on the phone | PARTIAL | PASS | Medium |
| 18 | Encrypted traffic | PASS | PASS | High |
| 19 | Photo and document storage | PASS | MANUAL VERIFICATION REQUIRED | High |
| 20 | Notifications, analytics, adverts | PASS | PASS | Medium |
| 21 | Administrator access | PASS | PASS | High |
| 22 | Play Console tasks | FAIL | MANUAL VERIFICATION REQUIRED | Critical |
| 23 | Packages | PARTIAL | PARTIAL | Low |
| 24 | Android 16 layout and behaviour | FAIL | PARTIAL: fixed and tested, no Android 16 phone tried | High |
| 25 | Security review | PARTIAL | PASS in code | Critical |
| 26 | Production server | not checked | MANUAL VERIFICATION REQUIRED | Critical |
| 27 | Speed, errors and accessibility | PARTIAL | PASS where measured | Medium |
| 28 | Access for Google's reviewers | FAIL | PARTIAL: written and tested, accounts not made | Critical |
| 29 | Store listing and graphics | FAIL | PARTIAL: text, icon and banner ready, no screenshots | Critical |

## 1. Delete an account in the app

- **Policy:** [Account deletion](https://support.google.com/googleplay/android-developer/answer/13327111): an app that lets people create accounts must let them start deletion inside it.
- **Before:** Nobody could delete their own account. Staff could only suspend and hide one.
- **Now:** Profile, Delete account. The page explains what is deleted and kept, asks for a tick, the password and a final yes, sends one request at a time, then clears the phone and returns to the welcome screen. The server erases or blanks personal data in one transaction, ends every sign-in, and removes files in a queue that retries.
- **Files:** `mobile_app/broker_app/lib/features/profile/screens/delete_account_screen.dart`, `backend/api/app/Actions/Account/`, `backend/api/app/Jobs/EraseDeletedAccountFiles.php`.
- **Gaps:** Deletion waits while paid stays, refunds, bids or an organization with members are open; administrators cannot delete themselves. The owner approved the retention periods on 29 December 2026 ([RETENTION.md](RETENTION.md)); a legal check is still advised. Deletion requested by staff for someone else still only suspends and hides the account.
- **Verification:** `AccountDeletionTest` (12), `delete_account_test.dart` (5). Still to do: delete a test account on a phone against the updated server.

## 2. Delete an account on the web

- **Policy:** the same page: a working web link that names the app, usable without installing it.
- **Before:** None.
- **Now:** `/delete-account` on the API server emails a code, then deletes. It answers the same whether or not the address has an account.
- **Files:** `backend/api/app/Http/Controllers/DeleteAccountPageController.php`, `backend/api/resources/views/legal/delete-account.blade.php`.
- **Gaps:** Not live until the server is updated.
- **Verification:** `DeleteAccountPageTest` (9). Still to do: open the live page and confirm the code email arrives.

## 3. Agree to terms before posting

- **Policy:** [User-generated content](https://support.google.com/googleplay/android-developer/answer/9876937): people must accept terms that define and prohibit objectionable content before they post.
- **Before:** No terms existed.
- **Now:** Sign-up has an agreement box. The server refuses listings, photos, messages and reviews with code 428 until the current version is accepted, and stores the version and time. App and website then ask and send the post again. The pages stay reachable from Profile, signed in or out.
- **Files:** `backend/api/app/Http/Middleware/RequirePolicyAcceptance.php`, `backend/api/config/policies.php`, `mobile_app/broker_app/lib/features/safety/widgets/policy_agreement.dart`, `web_app/src/lib/policyPrompt.ts`.
- **Gaps:** App versions installed before this change cannot show the question, so their owners cannot post until they update.
- **Verification:** `ContentSafetyTest`, `policy_agreement_test.dart`, `safety_test.dart`, `policyPrompt.test.mjs`.

## 4. Report content and people

- **Policy:** the user-generated content policy: an in-app way to report content and users.
- **Before:** Only properties, with four reasons.
- **Now:** Properties, lodgings, photos, people, messages and reviews, with seven reasons. Limits: 5 a minute and 30 a day per person. Reporting the same thing twice does not add a second report.
- **Files:** `backend/api/app/Actions/Safety/ReportContentAction.php`, `mobile_app/broker_app/lib/features/safety/`, `web_app/src/components/safety/`.
- **Gaps:** Auctions have no report button of their own; the property behind one does.
- **Verification:** `ContentSafetyTest`, `safety_test.dart`, `premium_detail_test.dart`, `messaging_screen_test.dart`, `reporting.test.mjs`.

## 5. Block people

- **Policy:** the user-generated content policy: blocking where people deal with each other one to one.
- **Before:** None.
- **Now:** The server refuses messages, bookings and reviews between the two and hides their listings from each other. The app and website have block buttons and a Blocked people page.
- **Files:** `backend/api/app/Services/UserBlocks.php`, `mobile_app/broker_app/lib/features/safety/screens/blocked_people_screen.dart`.
- **Gaps:** Someone can return with a new account. WhatsApp and email happen outside the app.
- **Verification:** `ContentSafetyTest`, `safety_test.dart`.

## 6. Moderation that works day to day

- **Policy:** the user-generated content policy: moderation that is effective and continuing.
- **Before:** A website page for property reports with no action attached.
- **Now:** Staff see all reports in the app and on the website, and can remove content, suspend accounts, or dismiss. Every decision needs a reason and is logged. Suspended accounts' listings disappear. New reports alert staff.
- **Files:** `backend/api/app/Actions/Safety/ReviewContentReportAction.php`, `mobile_app/broker_app/lib/features/admin/screens/content_reports_screen.dart`, `web_app/src/features/admin/AdminReports.tsx`.
- **Gaps:** Named people must check the queue daily. The process is in [MODERATION.md](MODERATION.md).
- **Verification:** `ContentSafetyTest`, `content_reports_test.dart`.

## 7. Policy and help pages

- **Policy:** [User data](https://support.google.com/googleplay/android-developer/answer/10144311): a public policy, linked in the app and in Play Console, that matches what the app does.
- **Before:** The website had dead links.
- **Now:** `/privacy-policy`, `/terms-and-conditions`, `/community-guidelines`, `/refund-policy`, `/support` and `/delete-account` on the API server. They need no sign-in, fit phones, and are linked from registration, Profile (Help and policies), booking payment and the website. The refund page reads the same settings that calculate refunds. `/privacy` and `/terms` lead to the new addresses.
- **Held back until approved:** The four policy pages show "being finalised" until the business name, address, service companies and support email are set, and the owner approves that exact version ([DEPLOYMENT.md](DEPLOYMENT.md)). Until then nobody is asked to agree to them.
- **Files:** `backend/api/resources/views/legal/`, `backend/api/app/Services/PolicyPages.php`, `mobile_app/broker_app/lib/core/config/legal_links.dart`, `web_app/nginx.conf`.
- **Owner to confirm:** business name and address; registration with the Personal Data Protection Office; companies that host, store and email; where data is kept; how long backups live. A lawyer should read the wording.
- **Verification:** `PolicyPagesTest`, `policy_agreement_test.dart`, `profile_screen_test.dart`. Still to do: open all six on the live server.

## 8. Data safety form

- **Policy:** [Data safety](https://support.google.com/googleplay/android-developer/answer/10787469).
- **Now:** Proposed answers for all 16 data types, with the reason and the code behind each, are in [DATA_SAFETY.md](DATA_SAFETY.md).
- **Verification:** The owner enters them in Play Console and checks them against the live server.

## 9. Production server address

- **Policy:** the app must work for reviewers and users ([app functionality](https://support.google.com/googleplay/android-developer/answer/9898783)).
- **Status:** FAIL. `mobile_app/broker_app/assets/config/production.json` is empty, and builds made so far point to `dabroker-staging.duckdns.org`.
- **Proposed:** The owner chooses a domain they control. Build with `APP_ENV=production` and that address. The policy links follow it automatically.
- **Now:** A release build without an address stops with an error. Before, it quietly used a developer's address.
- **Also:** `local.json`, `development.json` and `local_override.json` ship inside the release. They hold no secrets, but do not need to be there.
- **Verification:** Install the bundle from Play's internal test and sign in.

## 10. Release signing and app bundle

- **Policy:** [App bundles and Play App Signing](https://support.google.com/googleplay/android-developer/answer/9842756) are required for new apps.
- **Status:** Signing reads four environment variables (`mobile_app/broker_app/android/app/build.gradle.kts`). Without them the build is unsigned and Play refuses it.
- **Now:** The existing key is kept and used. Building, backup and checks are in [RELEASE.md](RELEASE.md). Git now also ignores `.p12` files, the kind this key is.
- **Gaps:** The key needs a backup away from this computer. Raise `version:` in `pubspec.yaml` for every upload.
- **Checked on 29 December 2026:** A 67.6 MB bundle was built and signed with the existing key. Its signature, version, target, permissions and libraries were checked. It points at the staging server, so it is not the one to upload.
- **Verification:** Build the signed bundle with the production address and upload it to internal testing.

## 11. Target API level

- **Policy:** [Target API level](https://support.google.com/googleplay/android-developer/answer/11926878): new apps and updates must target API 36.
- **Status:** PASS. Target and compile 36, minimum 24 (Android 7). Flutter 3.50.1, Gradle 9.5.0, Android Gradle Plugin 9.3.1 with its own Kotlin, Java 21 to build and 11 in code, NDK 28.2. This set built the release bundle. Do not change the app ID, `com.dabroker.app`.
- **64-bit:** The bundle holds the whole app for 32-bit ARM, 64-bit ARM and 64-bit Intel. APKs built with `--target-platform android-arm`, such as the `DaBroker-staging-*.apk` files on this computer, hold it only for 32-bit ARM. Never share those: they contain some 64-bit files but not the app, so 64-bit phones may fail to open them.

## 12. 16 KB memory pages

- **Policy:** [16 KB page sizes](https://developer.android.com/guide/practices/page-sizes). Google's pages gave different dates over time; the newest says updates without support are refused from 1 February 2027.
- **Status:** PASS. All four native libraries in the release build, for both 64-bit processor types, are aligned to 16 KB or more, and the bundle tells Google Play to package them at 16 KB (`PAGE_ALIGNMENT_16K`).
- **Not checked:** running on a 16 KB device. The test phone and both emulator images on this computer use 4 KB. Before release, run the app once on an emulator image marked "16 KB Page Size", or see Play Console's own result after the first upload.

## 13. Location permission

- **Policy:** [Precise location](https://support.google.com/googleplay/android-developer/answer/17033915): every app that asks for `ACCESS_FINE_LOCATION` must complete a declaration in Play Console. The page makes this mandatory from 27 January 2027.
- **Before and now:** The app asks only when someone taps to use their location, never in the background. Uses: nearby stays, and filling in a listing's map position (`mobile_app/broker_app/lib/core/providers/location_provider.dart`).
- **Gaps:** The declaration. Nearby search would work with approximate location; only the listing position benefits from precise.
- **Proposed:** Declare "set the exact map position of a property being listed". If Google refuses, remove `ACCESS_FINE_LOCATION`; owners can still move the pin by hand. Apps targeting API 37 must use Android's location button, so plan for that with the next target change.
- **Verification:** Play Console accepts the declaration.

## 14. Other permissions

- **Policy:** [Sensitive permissions](https://support.google.com/googleplay/android-developer/answer/16558241).
- **Before:** The app asked to send notifications the first time it opened, before anyone had an account. The WhatsApp buttons first asked Android whether WhatsApp could open, which Android 11 and later may refuse to answer.
- **Now:** It asks after sign-in. The WhatsApp buttons simply try, and say so if nothing opens. Nothing had to be removed. Every permission and its reason is in [PERMISSIONS.md](PERMISSIONS.md).
- **Verification:** `notification_service_test.dart`; the merged manifest.

## 15. Payments

- **Policy:** [Payments](https://support.google.com/googleplay/android-developer/answer/9858738): Play Billing is required for digital features, not for physical services. The policy does not name accommodation; we read a stay as a physical service.
- **Status:** PASS. Stays are paid through Flutterwave on its own payment page. Owner plans and property boosts are digital features, and release builds cannot buy them (`allowSandboxCheckout: kDebugMode`).
- **Details:** [PAYMENTS.md](PAYMENTS.md) lists every kind of payment.
- **Rule to keep:** Never sell plans or boosts inside the Android app without Play Billing.
- **Verification:** Real Flutterwave payments have not been tested; test keys are still needed.

## 16. Honest content

- **Policy:** [Misleading claims](https://support.google.com/googleplay/android-developer/answer/9888077).
- **Before:** The website showed invented guest reviews, a made-up rating chart and invented contact details.
- **Now:** Those are replaced by real reviews, policy links and the support email.
- **Gaps:** Replace the listings whose title starts with "DEMO:" before launch. The website still has a made-up service fee on its booking page and invented user counts on its sign-in page. The app has neither.

## 17. Data on the phone

- **Policy:** the user data policy: handle personal data securely.
- **Before:** Android could copy app data to cloud backups.
- **Now:** Backups and phone-to-phone copies are off. Sign-ins are in Android's protected storage; offline bookings are encrypted and need the phone's unlock. Deleting the account clears all of it.
- **Files:** `AndroidManifest.xml`, `res/xml/data_extraction_rules.xml`, `lib/core/storage/`.

## 18. Encrypted traffic

- **Status:** PASS. Unencrypted traffic is allowed only in debug builds; `AppConfig` rejects such addresses in production.

## 19. Photo and document storage

- **Status in code:** PASS. Listing photos are public, identity documents private, hidden photo data is removed on upload.
- **Verification:** On the live server, confirm deleted accounts' files really disappear from storage, and that server backups expire. Backups may keep deleted data until they do.

## 20. Notifications, analytics, adverts

- **Status:** PASS. Firebase delivers notifications, and people can refuse them. There are no analytics or advertising packages.

## 21. Administrator access

- **Status:** PASS. The server checks a staff role on every admin request, and administrators need a second code to sign in.
- **For Google's reviewers:** give normal accounts, not an administrator (section 28).

## 22. Play Console tasks for the owner

- Developer account, identity check, and store details with real screenshots (section 29).
- A personal account created after 13 November 2023 must first run a [closed test with 12 testers for 14 days in a row](https://support.google.com/googleplay/android-developer/answer/14151465).
- App access: working accounts for reviewers (section 28).
- Privacy policy link, account deletion link, Data safety, content rating (users interact, share location in listings, content is moderated), target audience 18 and over, no adverts.
- Location declaration (section 13).

## 23. Packages

- **Status:** `hive`, `hive_flutter`, `flutter_svg`, `carousel_slider`, `cupertino_icons` and `riverpod_annotation` are not used by any app file, and `flutter_launcher_icons` belongs with the development tools. Harmless; remove them in a separate change.

## 24. Android 16 layout and behaviour

- **Policy:** [Behaviour changes for apps that target Android 16](https://developer.android.com/about/versions/16/behavior-changes-16).
- **Before:** On Android 15 and later, apps draw behind the phone's navigation buttons. 26 pages did not allow for it, so their last button could sit under them. Your test phone runs Android 10, where this cannot be seen.
- **Now:** One wrapper keeps every page above the buttons, with and without the keyboard. Older phones look the same.
- **Also checked in code:** The back gesture uses Flutter's supported `PopScope`. No screen forces an orientation, so large screens are not affected.
- **File:** `mobile_app/broker_app/lib/core/widgets/system_navigation_inset.dart`.
- **Verification:** `system_navigation_inset_test.dart`. **Not done:** a run on a real Android 15 or 16 phone. This computer had too little free memory to run the emulator safely.

## 25. Security review

The full review, with a test for each fix, is in [the threat model](../security_threat_model.md). It was checked again for this release.

| Area | Result |
|---|---|
| Access control, other people's records, listing edits | PASS: ownership checks on every route that takes an ID; tests in `tests/Feature/Security/` |
| SQL injection, mass assignment, scripts in pages | PASS: bound values, validated fields, no raw output of what people type |
| Uploads | PASS: type, content, size and ownership checked; photos are redrawn, documents private |
| Tokens and secrets | PASS: tokens in protected storage; no private key in the repository or app. The Firebase key in the app is a public identifier |
| Limits, administration, webhooks, allowed websites | Fixed: routes shared one request count, so a few wrong passwords also blocked the password reset, and a few chat messages blocked an enquiry. Each route now has its own count (`RouteLimitTest`); the sizes are the same. The rest PASS: staff role on every admin request; signed webhooks; no wildcard |
| Logs | Fixed: an unexpected sign-in error could write database details to the log |
| Libraries | Fixed: four backend libraries had published weaknesses, two of them rated high. `npm audit` was clean. The app's package tool reported no advisories; two build-only packages are discontinued |
| Debug and encryption | PASS from outside: no debug pages, HTTPS only |

## 26. Production server

- **Now:** `php artisan production:check` tests the server's setup without showing secrets. Update and rollback steps, and what is known so far, are in [DEPLOYMENT.md](DEPLOYMENT.md).
- **Gaps:** No backup job or error monitoring was found in the project. Mode, workers, storage and email can only be checked on the server.
- **Verification:** `ProductionCheckTest`; the owner runs the command on the server.

## 27. Speed, errors and accessibility

Changes were made only where something was measured or visibly wrong.

| Area | Found | Done |
|---|---|---|
| Server lists | With 20,000 properties and 5,000 accommodations, most lists took 0.05 to 0.2 seconds and 3 to 9 database queries on this computer. Word search took 0.2 to 1 second | Two database indexes were tried. They saved at most 0.03 seconds, less than the difference between repeat runs, so none was added |
| Page sizes, repeated queries | Already limited, with a test that counts queries (`ListQueryCountTest`) | – |
| Photos on the server | Already resized and sent as WebP | – |
| Download size | A 1.77 MB logo picture was packed into the app to be shown at thumbnail size | Replaced by an 8 KB copy |
| Memory | Two screens loaded photos at full size | They now load at screen width |
| A part of a screen that fails | Released apps showed an empty grey box | It now says so in words |
| Screen readers | 22 icon buttons had no name, including show password and delete room | All named. A test fails if a new one has none |
| Start-up | About 1.1 seconds on the test phone, [measured earlier](../startup_performance.md) | Not measured again |
| Loading, empty and failed states, retries, small screens | Already present, with tests | – |

- **Files:** `mobile_app/broker_app/lib/core/widgets/failed_section.dart`, `mobile_app/broker_app/assets/images/dabroker_logo.webp`.
- **Gaps:** Word search reads every listing, so revisit it if there are tens of thousands. Map images come from OpenStreetMap's free server, which may refuse heavy use; choose a paid map provider before growth. Neither affects launch.
- **Verification:** `failed_section_test.dart`. The database used for timing was a temporary MariaDB, not the live MySQL server.

## 28. Access for Google's reviewers

- **Policy:** [Sign-in details for review](https://support.google.com/googleplay/android-developer/answer/15748846): always valid, reusable, with no one-time code.
- **Now:** Ordinary accounts already meet this once their email is confirmed, so no bypass was built. The accounts to make and the text for Play Console are in [REVIEWER_ACCESS.md](REVIEWER_ACCESS.md). No password is in Git.
- **Gaps:** The owner must create the accounts on the live server.
- **Verification:** `ReviewerSignInTest`: guest, owner and host accounts sign in three times from three addresses, and no code is sent.

## 29. Store listing and graphics

- **Policy:** [Store listing](https://support.google.com/googleplay/android-developer/answer/9859152) and [graphics](https://support.google.com/googleplay/android-developer/answer/9866151).
- **Now:** Text within the limits, a 512 × 512 icon and a 1024 × 500 banner are in [STORE_LISTING.md](STORE_LISTING.md). Features that are switched off or exist only on the website are left out.
- **Gaps:** Support email, website and production address. Screenshots, because the only listings to photograph are marked "DEMO:".
- **Verification:** The owner compares the text with the released app.
