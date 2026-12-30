# Google Play readiness audit

Audited 29 December 2026 and updated 30 December 2026 after the owner's decisions, on branch `google-play-readiness`, for app `com.dabroker.app` 1.0.0 (1).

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
| 9 | Production server address in the release | FAIL | FAIL: `dabroker.app` is set, but its API answers 403 | Critical |
| 10 | Release signing and app bundle | PARTIAL | MANUAL VERIFICATION REQUIRED | Critical |
| 11 | Target API level | PASS | PASS | High |
| 12 | 16 KB memory pages | not checked | PASS | High |
| 13 | Location permission | PARTIAL | PASS | High |
| 14 | Other permissions | PARTIAL | PASS | Medium |
| 15 | Payments | PASS | PASS | High |
| 16 | Honest content | FAIL on the website | PARTIAL: "DEMO:" listings remain | High |
| 17 | Data on the phone | PARTIAL | PASS | Medium |
| 18 | Encrypted traffic | PASS | PASS | High |
| 19 | Photo and document storage | PASS | MANUAL VERIFICATION REQUIRED | High |
| 20 | Notifications, analytics, adverts | PASS | PASS | Medium |
| 21 | Administrator access | PASS | PASS | High |
| 22 | Play Console tasks | FAIL | MANUAL VERIFICATION REQUIRED | Critical |
| 23 | Packages | PARTIAL | PASS | Low |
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
- **For people who cannot sign in:** support uses `php artisan account:erase`, with the same rules. "Delete" in the staff pages still only suspends and hides.
- **Gaps:** Deletion waits while paid stays, refunds, bids or an organization with members are open; administrators cannot delete themselves. The owner approved the retention periods on 29 December 2026 ([RETENTION.md](RETENTION.md)); a legal check is still advised.
- **Verification:** `AccountDeletionTest` (14), `delete_account_test.dart` (5). Still to do: delete a test account on a phone against the updated server.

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
- **Auctions:** the button on an auction reports the property behind it.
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
- **Held back until approved:** The four policy pages show "being finalised" until the service companies and support email are set and that exact version is approved ([DEPLOYMENT.md](DEPLOYMENT.md)). The owner approved version `2026-12-30` for now; the two details are still missing. Until then nobody is asked to agree to them.
- **Files:** `backend/api/resources/views/legal/`, `backend/api/app/Services/PolicyPages.php`, `mobile_app/broker_app/lib/core/config/legal_links.dart`, `web_app/nginx.conf`.
- **Operator:** named as Wabwiire Edrick, an independent developer and not a registered company. A postal address is optional and shown only if given.
- **Owner to confirm:** registration with the Personal Data Protection Office; companies that host, store and email; where data is kept; how long backups live. A lawyer should read the wording.
- **Verification:** `PolicyPagesTest`, `policy_agreement_test.dart`, `profile_screen_test.dart`. Still to do: open all six on the live server.

## 8. Data safety form

- **Policy:** [Data safety](https://support.google.com/googleplay/android-developer/answer/10787469).
- **Now:** Proposed answers for all 16 data types, with the reason and the code behind each, are in [DATA_SAFETY.md](DATA_SAFETY.md).
- **Verification:** The owner enters them in Play Console and checks them against the live server.

## 9. Production server address

- **Policy:** the app must work for reviewers and users ([app functionality](https://support.google.com/googleplay/android-developer/answer/9898783)).
- **Status:** FAIL until `https://api.dabroker.app` works. The owner named the domain on 30 December 2026, and `production.json` holds the address. That day the API answered "403 Forbidden" to everything.
- **Now:** The app, website, API, policy links, allowed websites and cookies all take the domain from settings. Nginx, DNS, HTTPS and separate production steps are in [DEPLOYMENT.md](DEPLOYMENT.md). Staging is unchanged.
- **Safe builds:** a release without an HTTPS address stops with an error, and holds only the address file of its own environment.
- **Verification:** `app_config_test.dart`, `ProductionCheckTest`. The layout was run locally with a self-signed certificate. Still to do: fix the API on the real domain, then install from Play's internal test and sign in.

## 10. Release signing and app bundle

- **Policy:** [App bundles and Play App Signing](https://support.google.com/googleplay/android-developer/answer/9842756) are required for new apps.
- **Status:** Signing reads four environment variables (`mobile_app/broker_app/android/app/build.gradle.kts`). Without them the build is unsigned and Play refuses it.
- **Now:** The existing key is kept and used. Building, backup and checks are in [RELEASE.md](RELEASE.md). Git now also ignores `.p12` files, the kind this key is.
- **Gaps:** The key needs a backup away from this computer. Raise `version:` in `pubspec.yaml` for every upload.
- **Checked on 30 December 2026:** A 67.6 MB bundle was built with production settings and signed with the existing key. Its signature, version, target, permissions and contents were checked. It holds a placeholder address, so it is not the one to upload.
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

- **Policy:** [Precise location](https://support.google.com/googleplay/android-developer/answer/17033915): apps that ask for `ACCESS_FINE_LOCATION` must complete a declaration.
- **Before:** The app asked for precise location, and could save the phone's position as a listing's position.
- **Now:** Only `ACCESS_COARSE_LOCATION`. The manifest removes precise and background location even if a package adds them, so no declaration is needed. The map no longer asks when it opens. "Show my area" only moves the map; the person places the pin and confirms it. Searching by name works without any permission.
- **Files:** `AndroidManifest.xml`, `lib/core/widgets/location_picker_screen.dart`, `lib/core/widgets/listing_wizard_steps.dart`.
- **Verification:** `maps_test.dart`, `map_refinement_test.dart`, `location_provider_test.dart`, `android_release_test.dart`, and the merged manifest of the release bundle. Still to do: try it on a phone.

## 14. Other permissions

- **Policy:** [Sensitive permissions](https://support.google.com/googleplay/android-developer/answer/16558241).
- **Before:** The app asked to send notifications the first time it opened, before anyone had an account. The WhatsApp buttons first asked Android whether WhatsApp could open, which Android 11 and later may refuse to answer.
- **Now:** It asks after sign-in. The WhatsApp buttons simply try, and say so if nothing opens. Nothing had to be removed. Every permission and its reason is in [PERMISSIONS.md](PERMISSIONS.md).
- **Verification:** `notification_service_test.dart`; the merged manifest.

## 15. Payments

- **Policy:** [Payments](https://support.google.com/googleplay/android-developer/answer/9858738): Play Billing is required for digital features, not for physical services. The policy does not name accommodation; we read a stay as a physical service.
- **Status:** PASS. By the owner's decision, the first release takes no payments. Server settings switch off paying for stays, plans and promotions, and direct requests are refused.
- **Details:** [PAYMENTS.md](PAYMENTS.md).
- **Rule to keep:** Never sell plans or boosts inside the Android app without Play Billing.
- **Verification:** `BookingPaymentTest`, `DigitalPurchasesTest`, `property_boost_test.dart`, `owner_management_test.dart`. Real Flutterwave payments have not been tested; test keys are still needed.

## 16. Honest content

- **Policy:** [Misleading claims](https://support.google.com/googleplay/android-developer/answer/9888077).
- **Before:** The website showed invented guest reviews, a made-up rating chart and invented contact details.
- **Now:** Those are replaced by real reviews, policy links and the support email.
- **Also removed:** a made-up 10% service fee on the website's booking pages and invented user counts on its sign-in pages. `releaseClaims.test.mjs` keeps them out.
- **Gaps:** Replace the listings whose title starts with "DEMO:" before launch.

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

## 23. Packages

- **Now:** `hive`, `hive_flutter`, `flutter_svg` and `carousel_slider` are removed, because no file used them. `flutter_launcher_icons` is a development tool now. No other version changed.
- **Left:** `cupertino_icons`, which Flutter's own iPhone controls can use, and `riverpod_annotation`, which belongs to a code generator. Both are harmless.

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

- **Now:** `php artisan production:check` tests the server's setup without showing secrets. Setup, update and rollback steps are in [DEPLOYMENT.md](DEPLOYMENT.md).
- **Backups:** `deploy/backup.sh` makes one encrypted copy a night, checks it, and can send it elsewhere. `deploy/restore-test.sh` proves that it can be restored. Both were tried here on a throwaway database.
- **Errors:** super admins are told in the app about unexpected errors. An outside service must still watch for a server that is down.
- **Demo accounts:** the demo seeders had public passwords and could have made an administrator in production. They are now refused there, and the check looks for their accounts.
- **Gaps:** None of this is installed yet. Mode, workers, storage and email can only be checked on the server.
- **Verification:** `ProductionCheckTest`, `ErrorMonitorTest`; the owner runs the command on the server.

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
