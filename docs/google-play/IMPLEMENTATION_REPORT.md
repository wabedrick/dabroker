# Google Play implementation report

For the owner, and for a developer taking over. State on 30 December 2026, branch `google-play-readiness`.

## Result

**DaBroker is not ready to release, and not yet fully compliant.** The code that could be finished on this computer is finished and tested. What remains needs the owner's decisions, the live server, real phones or Play Console. [RELEASE_CHECKLIST.md](RELEASE_CHECKLIST.md) is the list to work through.

The five things that block release:

1. On `dabroker.app`, the policy, support and account deletion addresses show the website instead of those pages. They open on `api.dabroker.app`.
2. The policy pages are held back until the owner supplies the support email and service companies. The owner has approved the text for now.
3. The production server has the new version, but `production:check`, real emails, account deletion and reporting have not been checked there.
4. No reviewer accounts and no real screenshots.
5. The new screens have not been used on a real phone.

## 1. Audited requirements

29 requirements, with evidence for each, are in [AUDIT.md](AUDIT.md). In short:

| State | Requirements |
|---|---|
| Pass | Deletion in the app, terms before posting, reporting, blocking, target Android version, 16 KB libraries, permissions including location, payments, data on the phone, encrypted traffic, notifications and adverts, administrator access, security in code, speed where measured |
| Built, waiting for something | Deletion on the web, moderation, policy pages, reviewer access, store listing, honest content, Android 15 and 16 layout |
| Only the owner, the server or Google can settle | Data safety form, signing and upload, live file storage, production server, Play Console tasks |
| Fail | Production address |

## 2. What already existed

Sign-up with email confirmation, password reset, administrator codes, property and accommodation listings, staff approval, identity checks, search, maps, bookings, auctions, messages, notifications, encrypted offline bookings, signed releases, request limits, private documents, photo cleaning, and a report button for properties only.

## 3. What was added

| Need | Added |
|---|---|
| Account deletion | In the app, on the website and at `/delete-account`; deletes files in the background and retries; keeps what the approved rules require ([RETENTION.md](RETENTION.md)) |
| Reporting | Properties, accommodation, photos, people, messages and reviews; seven reasons |
| Blocking | Stops messages, bookings and reviews, and hides listings, both ways |
| Moderation | One queue in the app and on the website; remove, suspend or dismiss, always with a reason |
| Terms | Agreement at sign-up or before the first post, by version |
| Public pages | Privacy, terms, guidelines, refunds, support, deletion. Held back until approved |
| Production check | `php artisan production:check` |
| Android 15 and 16 | Pages stay above the navigation buttons |
| Permissions | Notifications asked for after sign-in, not at first opening |
| Safe builds | A release build without an HTTPS address stops |
| Location | Approximate only. A listing's exact pin is placed and confirmed by hand |
| No live payments | Server settings, off by default, for paying for stays and for plans and promotions. Direct requests are refused, and the app and website hide the actions |
| Production beside staging | Settings, Nginx, HTTPS, DNS steps and a website build for separate addresses. No domain is written in the code |
| Backups | Nightly encrypted copy, checked, with a restore test |
| Errors | Super admins are told in the app about unexpected server errors |
| Operator | Named as an independent developer, not a company |
| Demo accounts | Their public passwords can no longer reach a production server |
| Release material | Store text, icon, banner, reviewer guide, data answers, test plan |

## 4. Files

276 files changed since the version before this work.

### Server (`backend/api/`)

<details><summary>New: 61</summary>

- `app/Actions/Account/CloseAccountCommitmentsAction.php`
- `app/Actions/Account/DeleteAccountAction.php`
- `app/Actions/Account/EraseAccountDataAction.php`
- `app/Actions/Account/EraseAccountFilesAction.php`
- `app/Actions/Account/GetAccountDeletionBlockersAction.php`
- `app/Actions/Safety/AcceptPoliciesAction.php`
- `app/Actions/Safety/BlockUserAction.php`
- `app/Actions/Safety/FindReportSubjectAction.php`
- `app/Actions/Safety/GetPolicyStatusAction.php`
- `app/Actions/Safety/RemoveReportedContentAction.php`
- `app/Actions/Safety/ReportContentAction.php`
- `app/Actions/Safety/ReviewContentReportAction.php`
- `app/Console/Commands/CheckProduction.php`
- `app/Console/Commands/EraseAccount.php`
- `app/Console/Commands/MaintainPrivacy.php`
- `app/Data/ReportSubject.php`
- `app/Http/Controllers/API/AccountDeletionController.php`
- `app/Http/Controllers/API/Admin/ModerationReportController.php`
- `app/Http/Controllers/API/ContentReportController.php`
- `app/Http/Controllers/API/FeatureController.php`
- `app/Http/Controllers/API/PolicyController.php`
- `app/Http/Controllers/API/UserBlockController.php`
- `app/Http/Controllers/DeleteAccountPageController.php`
- `app/Http/Middleware/RequirePolicyAcceptance.php`
- `app/Http/Middleware/ShowPublishedPolicies.php`
- `app/Http/Middleware/ThrottleEachRoute.php`
- `app/Http/Requests/Account/DeleteAccountRequest.php`
- `app/Http/Requests/Safety/ReportContentRequest.php`
- `app/Http/Requests/Safety/ReviewContentReportRequest.php`
- `app/Jobs/EraseDeletedAccountFiles.php`
- `app/Mail/AccountDeletedMail.php`
- `app/Models/AccountDeletion.php`
- `app/Models/AccountDeletionFile.php`
- `app/Models/ContentReport.php`
- `app/Models/PolicyAcceptance.php`
- `app/Models/UserBlock.php`
- `app/Services/ErrorMonitor.php`
- `app/Services/PolicyPages.php`
- `app/Services/ProductionReadiness.php`
- `app/Services/UserBlocks.php`
- `config/policies.php`
- `database/migrations/2026_12_29_000002_create_account_safety_tables.php`
- `resources/views/emails/account-deleted.blade.php`
- `resources/views/legal/account-deleted.blade.php`
- `resources/views/legal/delete-account.blade.php`
- `resources/views/legal/guidelines.blade.php`
- `resources/views/legal/layout.blade.php`
- `resources/views/legal/privacy.blade.php`
- `resources/views/legal/refunds.blade.php`
- `resources/views/legal/support.blade.php`
- `resources/views/legal/terms.blade.php`
- `resources/views/legal/unpublished.blade.php`
- `tests/Feature/Account/AccountDeletionTest.php`
- `tests/Feature/Account/DeleteAccountPageTest.php`
- `tests/Feature/Auth/ReviewerSignInTest.php`
- `tests/Feature/DigitalPurchasesTest.php`
- `tests/Feature/ProductionCheckTest.php`
- `tests/Feature/Safety/ContentSafetyTest.php`
- `tests/Feature/Safety/PolicyPagesTest.php`
- `tests/Feature/Security/ErrorMonitorTest.php`
- `tests/Feature/Security/RouteLimitTest.php`

</details>

<details><summary>Changed: 47</summary>

- `.env.example`
- `app/Actions/Auction/PlaceBidAction.php`
- `app/Actions/Inquiry/ReplyToInquiryAction.php`
- `app/Actions/Inquiry/SendPropertyInquiryAction.php`
- `app/Actions/Marketplace/SetMarketplaceFeatureFlagAction.php`
- `app/Actions/User/RegisterUserAction.php`
- `app/Data/Registration.php`
- `app/Enums/MarketplaceFeature.php`
- `app/Http/Controllers/API/AuthController.php`
- `app/Http/Controllers/API/BookingController.php`
- `app/Http/Controllers/API/BookingInquiryController.php`
- `app/Http/Controllers/API/FavoritePropertyController.php`
- `app/Http/Controllers/API/ListingPromotionController.php`
- `app/Http/Controllers/API/LodgingBrowseController.php`
- `app/Http/Controllers/API/MarketplaceCatalogController.php`
- `app/Http/Controllers/API/PropertyBrowseController.php`
- `app/Http/Controllers/API/PropertyReportController.php`
- `app/Http/Controllers/API/RatingController.php`
- `app/Http/Requests/Auth/RegisterRequest.php`
- `app/Http/Requests/Property/ReportPropertyRequest.php`
- `app/Http/Resources/PropertyInquiryResource.php`
- `app/Mail/OtpMail.php`
- `app/Models/Booking.php`
- `app/Models/PropertyInquiryMessage.php`
- `app/Models/Rating.php`
- `app/Providers/AppServiceProvider.php`
- `app/Services/AiPropertySearchService.php`
- `app/Services/BookingPaymentService.php`
- `app/Services/FlutterwaveClient.php`
- `app/Services/MarketplaceRollout.php`
- `app/Services/SecurityMonitor.php`
- `bootstrap/app.php`
- `composer.lock`
- `config/app.php`
- `config/flutterwave.php`
- `config/marketplace.php`
- `config/security.php`
- `database/seeders/DatabaseSeeder.php`
- `database/seeders/DemoAdminSeeder.php`
- `database/seeders/DemoPropertySeeder.php`
- `phpunit.xml`
- `resources/views/emails/otp.blade.php`
- `routes/api.php`
- `routes/console.php`
- `routes/web.php`
- `tests/Feature/BookingPaymentTest.php`
- `tests/Feature/Security/TrustedDeviceTest.php`

</details>

<details><summary>Removed, replaced by the new reporting code: 2</summary>

- `app/Actions/Moderation/ReportPropertyAction.php`
- `app/Actions/Moderation/ReviewPropertyReportAction.php`

</details>

### Phone app (`mobile_app/broker_app/`)

<details><summary>New: 32</summary>

- `android/app/src/main/res/xml/data_extraction_rules.xml`
- `assets/images/dabroker_logo.webp`
- `lib/core/api/policy_prompt.dart`
- `lib/core/config/legal_links.dart`
- `lib/core/providers/app_features_provider.dart`
- `lib/core/widgets/failed_section.dart`
- `lib/core/widgets/legal_links.dart`
- `lib/core/widgets/system_navigation_inset.dart`
- `lib/features/admin/models/content_report.dart`
- `lib/features/admin/providers/content_reports_provider.dart`
- `lib/features/admin/screens/content_reports_screen.dart`
- `lib/features/marketplace/widgets/digital_purchases_gate.dart`
- `lib/features/profile/providers/account_deletion_provider.dart`
- `lib/features/profile/screens/delete_account_screen.dart`
- `lib/features/safety/models/blocked_person.dart`
- `lib/features/safety/models/report_subject.dart`
- `lib/features/safety/providers/safety_providers.dart`
- `lib/features/safety/repositories/safety_repository.dart`
- `lib/features/safety/screens/blocked_people_screen.dart`
- `lib/features/safety/widgets/policy_agreement.dart`
- `lib/features/safety/widgets/report_sheet.dart`
- `test/core/api/policy_agreement_test.dart`
- `test/core/failed_section_test.dart`
- `test/core/providers/app_features_provider_test.dart`
- `test/core/widgets/system_navigation_inset_test.dart`
- `test/features/admin/content_reports_test.dart`
- `test/features/auth/password_reset_test.dart`
- `test/features/profile/delete_account_test.dart`
- `test/features/safety/safety_test.dart`
- `test/release/android_release_test.dart`
- `tool/live_server_flow.dart`
- `tool/run_live_server_flow.sh`

</details>

<details><summary>Changed: 69</summary>

- `android/.gitignore`
- `android/app/build.gradle.kts`
- `android/app/src/main/AndroidManifest.xml`
- `ios/Runner/Info.plist`
- `lib/app/router.dart`
- `lib/app/routes.dart`
- `lib/core/api/dio_client.dart`
- `lib/core/auth/auth_repository.dart`
- `lib/core/config/app_config.dart`
- `lib/core/maps/map_support.dart`
- `lib/core/notifications/firebase_push_messaging.dart`
- `lib/core/notifications/notification_service.dart`
- `lib/core/providers/app_providers.dart`
- `lib/core/storage/storage_service.dart`
- `lib/core/widgets/country_code_picker.dart`
- `lib/core/widgets/listing_detail_gallery.dart`
- `lib/core/widgets/listing_wizard_steps.dart`
- `lib/core/widgets/location_picker_screen.dart`
- `lib/features/admin/data/admin_repository.dart`
- `lib/features/admin/screens/admin_dashboard_screen.dart`
- `lib/features/auctions/screens/auction_detail_screen.dart`
- `lib/features/auth/providers/auth_provider.dart`
- `lib/features/auth/screens/email_verification_screen.dart`
- `lib/features/auth/screens/login_screen.dart`
- `lib/features/auth/screens/register_screen.dart`
- `lib/features/auth/screens/reset_password_screen.dart`
- `lib/features/auth/screens/welcome_screen.dart`
- `lib/features/bookings/widgets/booking_payment_section.dart`
- `lib/features/inquiries/screens/chat_screen.dart`
- `lib/features/inquiries/widgets/site_visit_card.dart`
- `lib/features/lodgings/screens/host_lodging_room_list_screen.dart`
- `lib/features/lodgings/screens/lodging_detail_screen.dart`
- `lib/features/lodgings/widgets/lodging_browse_widgets.dart`
- `lib/features/lodgings/widgets/lodging_detail_sections.dart`
- `lib/features/marketplace/screens/billing_history_screen.dart`
- `lib/features/marketplace/screens/marketplace_catalog_screen.dart`
- `lib/features/marketplace/screens/owner_dashboard_screen.dart`
- `lib/features/marketplace/screens/promotion_packages_screen.dart`
- `lib/features/marketplace/screens/subscriptions_screen.dart`
- `lib/features/notifications/models/activity_route.dart`
- `lib/features/notifications/providers/push_notifications_provider.dart`
- `lib/features/profile/screens/profile_screen.dart`
- `lib/features/properties/providers/property_detail_controller.dart`
- `lib/features/properties/providers/property_discovery_providers.dart`
- `lib/features/properties/screens/manage_rooms_screen.dart`
- `lib/features/properties/screens/owner_property_list_screen.dart`
- `lib/features/properties/screens/property_detail_screen.dart`
- `lib/features/properties/widgets/property_filters_sheet.dart`
- `lib/features/properties/widgets/property_inquiry_sheets.dart`
- `lib/features/splash/screens/splash_screen.dart`
- `lib/main.dart`
- `pubspec.lock`
- `pubspec.yaml`
- `test/core/config/app_config_test.dart`
- `test/core/notifications/notification_service_test.dart`
- `test/core/widgets/map_refinement_test.dart`
- `test/core/widgets/maps_test.dart`
- `test/features/auctions/auction_refinement_test.dart`
- `test/features/auth/auth_submit_buttons_test.dart`
- `test/features/auth/registration_email_test.dart`
- `test/features/details/premium_detail_test.dart`
- `test/features/inquiries/messaging_screen_test.dart`
- `test/features/marketplace/owner_management_test.dart`
- `test/features/marketplace/property_boost_test.dart`
- `test/features/marketplace/subscriptions_test.dart`
- `test/features/profile/profile_screen_test.dart`
- `test/features/properties/property_decimal_parsing_test.dart`
- `test/features/properties/property_detail_controller_test.dart`
- `test/support/profile_app_flows.dart`

</details>

<details><summary>Removed, replaced by the new reporting code: 1</summary>

- `lib/features/properties/repositories/listing_report_repository.dart`

</details>

### Website (`web_app/`)

<details><summary>New: 16</summary>

- `src/api/safety.ts`
- `src/components/safety/BlockButton.tsx`
- `src/components/safety/Dialog.tsx`
- `src/components/safety/PolicyAgreement.tsx`
- `src/components/safety/PolicyLinks.tsx`
- `src/components/safety/ReportButton.tsx`
- `src/features/admin/AdminReports.tsx`
- `src/features/profile/BlockedPeoplePage.tsx`
- `src/features/profile/DeleteAccountPage.tsx`
- `src/lib/apiAddress.ts`
- `src/lib/features.ts`
- `src/lib/policyPrompt.ts`
- `src/lib/reporting.ts`
- `tests/policyPrompt.test.mjs`
- `tests/releaseClaims.test.mjs`
- `tests/reporting.test.mjs`

</details>

<details><summary>Changed: 20</summary>

- `.env.example`
- `nginx.conf`
- `src/api/auth.ts`
- `src/api/lodgings.ts`
- `src/components/layout/Footer.tsx`
- `src/features/admin/AdminDashboard.tsx`
- `src/features/admin/AdminVerifications.tsx`
- `src/features/auctions/AuctionDetailPage.tsx`
- `src/features/auth/LoginPage.tsx`
- `src/features/auth/RegisterPage.tsx`
- `src/features/bookings/BookingDetailPage.tsx`
- `src/features/inquiries/ChatPage.tsx`
- `src/features/lodgings/LodgingDetailPage.tsx`
- `src/features/profile/ProfilePage.tsx`
- `src/features/properties/OwnerPropertyPage.tsx`
- `src/features/properties/PropertyDetailPage.tsx`
- `src/features/properties/PropertyPromotionPage.tsx`
- `src/lib/axios.ts`
- `src/routes/index.tsx`
- `src/types/index.ts`

</details>

<details><summary>Removed, replaced by the new reporting code: 1</summary>

- `src/features/admin/AdminPropertyReports.tsx`

</details>

### Documents and settings

<details><summary>New: 23</summary>

- `deploy/backup.sh`
- `deploy/production/dabroker-production-queue.service`
- `deploy/production/dabroker-production.cron`
- `deploy/production/env.example`
- `deploy/production/nginx-http.conf.template`
- `deploy/production/nginx-https.conf.template`
- `deploy/production/render-nginx.sh`
- `deploy/restore-test.sh`
- `docs/google-play/AUDIT.md`
- `docs/google-play/CLOSED_TESTING.md`
- `docs/google-play/DATA_SAFETY.md`
- `docs/google-play/DEPLOYMENT.md`
- `docs/google-play/IMPLEMENTATION_REPORT.md`
- `docs/google-play/MODERATION.md`
- `docs/google-play/PAYMENTS.md`
- `docs/google-play/PERMISSIONS.md`
- `docs/google-play/RELEASE.md`
- `docs/google-play/RELEASE_CHECKLIST.md`
- `docs/google-play/RETENTION.md`
- `docs/google-play/REVIEWER_ACCESS.md`
- `docs/google-play/STORE_LISTING.md`
- `docs/google-play/graphics/feature-graphic-1024x500.png`
- `docs/google-play/graphics/icon-512.png`

</details>

<details><summary>Changed: 4</summary>

- `.gitignore`
- `deploy/README.md`
- `docs/env_reference.md`
- `docs/security_threat_model.md`

</details>

## 5. Database

One migration: `2026_12_29_000002_create_account_safety_tables.php`.

- **New tables:** `account_deletions`, `account_deletion_files`, `user_blocks`, `policy_acceptances`.
- **`property_reports`:** five new columns, so that it holds every kind of report. `property_id` may now be empty. One new unique index.
- **Existing data:** nothing is deleted. Old reports are filled in with their owner.
- **Check first:** the unique index refuses two reports of one property by one person. The old code already prevented that. If the migration stops there, look at the duplicates and do not delete them blindly.

## 6. API

All under `/api/v1`. No address was removed.

| Method and address | Purpose |
|---|---|
| `GET /policies`, `POST /policies/accept` | Current version; agree to it |
| `GET /account/deletion`, `POST /account/deletion` | Can it be deleted; delete it |
| `GET`, `POST /blocks`, `DELETE /blocks/{user}` | Blocked people |
| `GET /features` | What is switched on: `online_payments`, `digital_purchases` |
| `POST /reports` | Report anything |
| `GET /admin/moderation/reports`, `PATCH …/{id}` | Staff queue |

**Changed:** posting listings, photos, messages, enquiries and reviews answers `428 policy_acceptance_required` until the person agrees. This starts only when the policy pages are published. Versions of the app installed before this change cannot show that question, so their owners must update to post.

**Web pages:** `/privacy-policy`, `/terms-and-conditions`, `/community-guidelines`, `/refund-policy`, `/support`, `/delete-account`. `/privacy` and `/terms` lead to the new addresses.

**Commands:** `privacy:maintain` runs daily. `account:erase` deletes an account for someone who cannot sign in. `production:check` checks a server.

## 7. Security and speed

**Limits that blocked ordinary people (found by the new end-to-end test):** Laravel added up requests to different pages under one count. Two wrong passwords followed by a password reset could answer "Too many attempts", and so could an enquiry after a few chat messages. Each route now counts for itself. The limits themselves are unchanged. One remains: five sign-ins a minute from one internet address. Mobile networks put many customers behind one address, so watch the `rate_limit.exceeded` entries in the security log as people join.

**Security:** an unexpected sign-in error could write database details to the log; four server libraries with published weaknesses were updated; signing key files of type `.p12` could have been added to Git by accident; the phone no longer copies app data to cloud backups. The wider review is in [the threat model](../security_threat_model.md).

**Speed:** the app no longer carries a 1.77 MB logo; two screens load photos at screen width. Lists were timed with 20,000 properties; two new indexes gave no clear gain and were not added. Numbers are in section 27 of [AUDIT.md](AUDIT.md).

## 8. Tests

### Automatic

| Suite | Tools | Database | Result |
|---|---|---|---|
| Server | PHPUnit | SQLite in memory, thrown away | 622 passed, 1 skipped, in three parts. One photo test failed when two parts shared a folder, and passed alone |
| Server, database-specific tests | PHPUnit | MySQL 8.4 test database on GitHub | Runs on GitHub for each push |
| Phone app | `flutter test` | None | 1,006 passed. Two of them failed in the full run, were corrected (one relied on timing, one counted requests) and passed on their own |
| Phone app | `flutter analyze`, `tool/check_architecture.dart` | – | No errors or warnings; architecture passed |
| Website | Node's test runner, TypeScript, Vite | – | 58 passed; types and production build clean |
| App and server together | `tool/run_live_server_flow.sh` | A new SQLite file, deleted afterwards | Passed on 30 December |

The last one is new. It runs the app's own networking code against a real server on this computer, with nothing imitated: public pages, sign-up and emailed codes, administrator code, property with photo, approval, search, accommodation, booking, messages, reports, removal by staff, blocking, password reset and account deletion. It refuses to run against any other server.

### By subject

| Subject | Server tests (`backend/api/tests/Feature/`) | App tests (`mobile_app/broker_app/test/`) |
|---|---|---|
| Registration and sign-in | `Auth/`, `Security/RouteLimitTest` (new) | `features/auth/` |
| Password reset | `Auth/AuthTest`, `Auth/EmailVerificationTest` | `features/auth/password_reset_test` (new; there was none) |
| Authorization | `Security/`, `Admin/AdministratorBoundaryTest` | `app/router_policy_test`, `core/auth/` |
| Properties | `Property/` | `features/properties/`, `features/marketplace/listing_wizard_test` |
| Accommodation | `Lodging/`, `HostLodgingEditTest` | `features/lodgings/` |
| Search and filters | `Property/PropertySearchTest`, `PremiumBrowseTest` | `features/browse/`, `core/widgets/marketplace_search_test` |
| Image upload | `ListingPhotoWorkflowTest`, `ListingPhotoCompressionTest`, `Property/PropertyMediaTest` | `core/widgets/listing_photo_editor_test`, `features/properties/property_photo_save_test` |
| Location | – | `core/providers/location_provider_test`, `core/widgets/maps_test`, `release/android_release_test` |
| Payments, plans and promotions switched off | `BookingPaymentTest`, `DigitalPurchasesTest` | `features/marketplace/property_boost_test`, `owner_management_test` |
| Server errors reach staff | `Security/ErrorMonitorTest` | – |
| Reporting, blocking, moderators | `Safety/ContentSafetyTest` | `features/safety/`, `features/admin/content_reports_test` |
| Account deletion | `Account/` | `features/profile/delete_account_test` |
| Policy and support links | `Safety/PolicyPagesTest` | `core/api/policy_agreement_test`, `features/profile/profile_screen_test` |
| Server errors | `RequestGuardOrderTest` | `core/errors/`, `core/utils/api_error_feedback_test` |
| Production settings | `ProductionCheckTest` | `core/config/app_config_test` |

### By hand

- The public pages were viewed at the width of a phone.
- Read-only requests were sent to the staging server. No test ran against it.
- The production layout ran on this computer with Nginx, PHP and a self-signed certificate: redirects, public pages, refused files, and signing in from the website's address to the API's.
- A backup was made, checked and restored in a throwaway database, including emoji.
- The release bundle's contents, permissions, version, signature and libraries were inspected.

### Not tested

| What | Why |
|---|---|
| The new screens on a real phone | The Galaxy A10s was connected, but in use and then locked |
| Android 7 to 9, and 11 to 16 | No such phones here, and too little free memory and disk for an emulator |
| A phone with 16 KB pages | None here. The libraries' alignment was checked instead |
| Installing the signed bundle | It holds a placeholder address |
| The production files on Linux, with a real domain and certificate | Needs the domain and the server |
| Delivery of real emails and notifications on the new version | Needs the live server |
| Flutterwave payments | Needs test keys |
| The live server's setup, storage and backups | Needs the owner to run `production:check` |
| Older phones upgrading over the current version | Needs the phone |

To run everything again:

```bash
cd backend/api && php -d extension=gd vendor/bin/phpunit
cd mobile_app/broker_app && flutter analyze && dart run tool/check_architecture.dart && flutter test
cd mobile_app/broker_app && bash tool/run_live_server_flow.sh
cd web_app && npm test && npm run build
```

## 9. Build

A signed bundle was built at `mobile_app/broker_app/build/app/outputs/bundle/release/app-release.aab` (67.6 MB; `com.dabroker.app`, 1.0.0 (1), target 36, minimum 24). It uses the existing key. It holds the real address, `api.dabroker.app`. It has not been tried on a phone yet. Details are in [RELEASE.md](RELEASE.md).

## 10. Remaining compliance issues

The five blockers above, and:

- Nobody is named to check reports every day.
- Listings marked "DEMO:" are on the staging server. Do not copy them to production.
- Money records are not erased automatically after 5 years.
- Backups, error alerts and the outside watch on `/ready` are written or described, but not installed on a server.
- A lawyer has not read the policies.

## 11. Decisions for the owner

| Decision | Suggestion |
|---|---|
| Service companies | Those that host the server, store files and send email |
| Postal address on the policy pages | Optional. Leave out a home address you do not want public |
| Support email | One read daily |
| A lawyer's reading of the policy text | Advised. The owner has approved it for now |
| The icon on the phone | Match it to the store icon |
| Merge this branch into `main` | Yes, before updating the server |

## 12. Deployment and going back

[DEPLOYMENT.md](DEPLOYMENT.md) has the settings, commands, checks and rollback. The owner's production server was set up on 30 December 2026. Order for later updates: merge, back up, update the server, run the check, read the published policies, then release the app. The app needs the new server, so never the other way round.

## 13. Only in Play Console

Developer account and identity check; app signing; Data safety; app access; content rating; target audience; ads; privacy and deletion links; store listing; closed test and application for production; pre-launch report; staged release.
