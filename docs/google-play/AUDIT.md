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
| 7 | Privacy policy, in the app and public | FAIL | PARTIAL: draft, not live | Critical |
| 8 | Data safety form | FAIL | MANUAL VERIFICATION REQUIRED | Critical |
| 9 | Production server address in the release | FAIL | FAIL: owner decision | Critical |
| 10 | Release signing and app bundle | PARTIAL | MANUAL VERIFICATION REQUIRED | Critical |
| 11 | Target API level | PASS | PASS | High |
| 12 | 16 KB memory pages | not checked | PASS | High |
| 13 | Location permission | PARTIAL | MANUAL VERIFICATION REQUIRED | High |
| 14 | Other permissions | PASS | PASS | Medium |
| 15 | Payments | PASS | PASS | High |
| 16 | Honest content | FAIL on the website | PARTIAL | High |
| 17 | Data on the phone | PARTIAL | PASS | Medium |
| 18 | Encrypted traffic | PASS | PASS | High |
| 19 | Photo and document storage | PASS | MANUAL VERIFICATION REQUIRED | High |
| 20 | Notifications, analytics, adverts | PASS | PASS | Medium |
| 21 | Administrator access | PASS | PASS | High |
| 22 | Play Console tasks | FAIL | MANUAL VERIFICATION REQUIRED | Critical |
| 23 | Packages | PARTIAL | PARTIAL | Low |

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

## 7. Privacy policy

- **Policy:** [User data](https://support.google.com/googleplay/android-developer/answer/10144311): a public policy, linked in the app and in Play Console, that matches what the app does.
- **Before:** The website had dead links.
- **Now:** `/privacy`, `/terms` and `/community-guidelines` on the API server, linked from the app and website.
- **Files:** `backend/api/resources/views/legal/`.
- **Gaps:** The wording is a draft that needs the owner's and preferably a lawyer's review. `SUPPORT_EMAIL` must be a mailbox someone reads.
- **Verification:** Open all three on the live server.

## 8. Data safety form

- **Policy:** [Data safety](https://support.google.com/googleplay/android-developer/answer/10787469).
- **Now:** Proposed answers are in [DATA_SAFETY.md](DATA_SAFETY.md).
- **Verification:** The owner enters them in Play Console and checks them against the live server.

## 9. Production server address

- **Policy:** the app must work for reviewers and users ([app functionality](https://support.google.com/googleplay/android-developer/answer/9898783)).
- **Status:** FAIL. `mobile_app/broker_app/assets/config/production.json` is empty, and builds made so far point to `dabroker-staging.duckdns.org`.
- **Proposed:** The owner chooses a domain they control. Build with `APP_ENV=production` and that address. The policy links follow it automatically.
- **Also:** `local.json`, `development.json` and `local_override.json` ship inside the release. They hold no secrets, but do not need to be there.
- **Verification:** Install the bundle from Play's internal test and sign in.

## 10. Release signing and app bundle

- **Policy:** [App bundles and Play App Signing](https://support.google.com/googleplay/android-developer/answer/9842756) are required for new apps.
- **Status:** Signing reads four environment variables (`mobile_app/broker_app/android/app/build.gradle.kts`). Without them the build is unsigned and Play refuses it.
- **Gaps:** The key needs a backup away from this computer. Raise `version:` in `pubspec.yaml` for every upload.
- **Checked on 29 December 2026:** `flutter build appbundle --release` produced a 69 MB bundle, unsigned and pointing at the staging server, so it proves the build works but is not the one to upload. Flutter ended with "failed to strip debug symbols"; the bundle's contents show every library stripped and its symbols packed alongside.
- **Verification:** Build the signed bundle with the production address and upload it to internal testing.

## 11. Target API level

- **Policy:** [Target API level](https://support.google.com/googleplay/android-developer/answer/11926878): new apps and updates must target API 36.
- **Status:** PASS. Target 36, minimum 24. Do not change the app ID, `com.dabroker.app`.

## 12. 16 KB memory pages

- **Policy:** [16 KB page sizes](https://developer.android.com/guide/practices/page-sizes). Google's pages gave different dates over time; the newest says updates without support are refused from 1 February 2027.
- **Status:** PASS. All four native libraries in the release build, for both 64-bit processor types, are aligned to 16 KB or more. Android's own check on a 16 KB device or emulator has not been run.

## 13. Location permission

- **Policy:** [Precise location](https://support.google.com/googleplay/android-developer/answer/17033915): every app that asks for `ACCESS_FINE_LOCATION` must complete a declaration in Play Console. The page makes this mandatory from 27 January 2027.
- **Before and now:** The app asks only when someone taps to use their location, never in the background. Uses: nearby stays, and filling in a listing's map position (`mobile_app/broker_app/lib/core/providers/location_provider.dart`).
- **Gaps:** The declaration. Nearby search would work with approximate location; only the listing position benefits from precise.
- **Proposed:** Declare "set the exact map position of a property being listed". If Google refuses, remove `ACCESS_FINE_LOCATION`; owners can still move the pin by hand. Apps targeting API 37 must use Android's location button, so plan for that with the next target change.
- **Verification:** Play Console accepts the declaration.

## 14. Other permissions

- **Policy:** [Sensitive permissions](https://support.google.com/googleplay/android-developer/answer/16558241).
- **Status:** PASS. Internet, notifications, fingerprint, and small ones added by packages. Photos use Android's picker, so no storage permission is asked for. No contacts, SMS, calls, camera or background location.
- **File:** `mobile_app/broker_app/android/app/src/main/AndroidManifest.xml`.

## 15. Payments

- **Policy:** [Payments](https://support.google.com/googleplay/android-developer/answer/9858738): Play Billing is required for digital features, not for physical services. The policy does not name accommodation; we read a stay as a physical service.
- **Status:** PASS. Stays are paid through Flutterwave on its own payment page. Owner plans and property boosts are digital features, and release builds cannot buy them (`allowSandboxCheckout: kDebugMode`).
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
- **For Google's reviewers:** give a normal test account, not an administrator.

## 22. Play Console tasks for the owner

- Developer account, identity check, and store details with real screenshots.
- A personal account created after 13 November 2023 must first run a [closed test with 12 testers for 14 days in a row](https://support.google.com/googleplay/android-developer/answer/14151465).
- App access: a working test account for reviewers.
- Privacy policy link, account deletion link, Data safety, content rating (users interact, share location in listings, content is moderated), target audience 18 and over, no adverts.
- Location declaration (section 13).

## 23. Packages

- **Status:** `hive`, `hive_flutter`, `flutter_svg`, `carousel_slider`, `cupertino_icons` and `riverpod_annotation` are not used by any app file, and `flutter_launcher_icons` belongs with the development tools. Harmless; remove them in a separate change.
