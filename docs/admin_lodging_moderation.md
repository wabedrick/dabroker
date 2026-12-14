# Admin lodging review

## What changed

Manage Lodgings now uses photo cards with status, nightly price, location, host and room/guest details. Actions wrap on small screens and with enlarged text, and colours follow the selected theme. Pending, Approved and Rejected tabs remain. Lists are lazy, load later pages explicitly and retain their last successful content when a refresh fails.

The previous Approve callback neither awaited its request nor presented exceptions. A failed verification check therefore looked like an unresponsive button. Approval and rejection now require confirmation, show progress, prevent duplicate submissions and display actionable errors on the listing. Rejection requires a trimmed explanation. Decisions validate the returned listing ID and status before reporting success; both wrapped and unwrapped response envelopes are supported. Successful decisions refresh the status lists and dashboard.

**Verify host & lodging** opens the latest host identity and lodging ownership cases for that specific stay, including host details and publication requirements even when no request exists. Old queue filters cannot hide those cases. Missing context from an older backend is shown as unavailable rather than displaying unrelated applicants. Organization checks remain accessible through the main verification queue.

Verification gates, independent-review rules, administrator boundaries, super-admin-only privileges and deletion-request approval remain enforced. This change does not grant an administrator an identity-verification bypass. Account changes clear the feed and decision state, and prevent confirmations from being submitted under another account.

The admin list now includes its media relation. Moderation list/review requests bypass the shared HTTP cache, and the backend list sends `Cache-Control: private, no-store`, so a cached Pending response cannot hide a successful approval. No automatic approval POST retry was added. After interrupted delivery, refresh before deciding whether to retry.

## Deployment

### In-person lodging verification follow-up

Owner identity and lodging ownership/location are separate publication checks. The original in-person override only covered property owners, so an existing owner statement could leave a lodging blocked on its own ownership/location review.

Manage Lodgings now exposes **Verify host & lodging**, plus **Resolve verification** directly on a blocked approval. The scoped review shows separate host identity and lodging ownership/location statuses. Independent super admins can use **Verify lodging in person** with a meaningful statement and two explicit confirmations: host identity, and the lodging's ownership and listed location. The API records missing/expired/stale reviews and audit entries transactionally; retries reuse current approvals. An existing valid owner statement is preserved. Other lodgings do not inherit this listing-specific ownership review.

This action does not publish the lodging. After the review reports ready, use **Return to approve lodging**, then **Approve**. Email, organization/authorization, self-review and organizational independence checks remain enforced. Ordinary admins retain document review, without the in-person override. Account changes cannot reuse an open in-person confirmation. Returning from review clears obsolete approval errors and reloads the list.

The follow-up adds `POST /api/v1/admin/marketplace/lodgings/{public_id}/verify-in-person`, limited to ten requests per minute. It requires `reason` (10–1000 trimmed meaningful characters), `in_person_confirmed` and `location_confirmed`. Both app and backend must be updated. No new migration is introduced; the existing verification-method migration from the earlier property-owner feature remains required.

Follow-up validation: 44 Flutter admin tests passed, including the complete blocked-approval → in-person verification → publication flow in both themes with enlarged text, existing property-owner review, ordinary-admin exclusion, account changes and error clearing. Sixteen backend tests passed with 140 assertions using in-memory SQLite, with local PHP GD loaded for media tests. Pint passed for the four backend files. Targeted Dart analysis has no errors or warnings; four informational Material-import deprecations remain. No live lodging was approved during testing.

### Update the Droplet

Both the Flutter app and backend must be updated for the complete flow. This change adds no migration, dependency installation or environment variable; follow earlier release instructions for any pending migrations from previous changes. Production deployment has not been performed by the agent.

On the Droplet:

```sh
cd /var/www/dabroker/dabroker/backend/api
git pull --ff-only origin main
php artisan optimize:clear
sudo systemctl reload php8.3-fpm
```

Hosts can submit identity evidence from **Profile → My owner verification**. Lodging-specific evidence is available from their lodging's menu under **Optional ownership evidence**; whether it is required for publication follows the existing backend verification policy. Missing email verification must be completed by the host. Administrative review never fabricates a host's email verification.

## Validation

- 43 Flutter admin tests passed, including both themes with enlarged text, successful approval/rejection, verification errors, scoped review navigation, account changes, pagination and staff access boundaries.
- An additional test with the real Dio cache interceptor passed: a fresh cached Pending response was populated, then a successful approval was followed by a moderation fetch that reached the server and returned the updated state. This gives 44 distinct Flutter checks.
- 32 backend tests passed with 245 assertions using an isolated in-memory SQLite database. After adding the no-store header, the nine lodging-specific tests passed again with 46 assertions. Coverage includes admin/super-admin publication, missing verification, latest-case isolation, absent submissions, photo serialization and non-staff denial.
- Targeted analysis has no errors or warnings, with three informational Material import deprecations. The changed PHP files pass Pint.
- Android debug build against the hosted staging API passed and was installed on the connected Samsung. The final repository, providers and admin screens were verified in the APK kernel, and the installed app process started. No real lodging was approved, rejected or deleted during testing.

## Manual checklist

1. Open Manage Lodgings as an admin and check each status tab, photos/fallbacks, host details and Load more.
2. Approve a test stay whose required verification is complete. Confirm it moves to Approved and a success message appears.
3. Try an incompletely verified test stay. Read the inline requirements and open Verify host & lodging (or Resolve verification); confirm the correct host and stay appear.
4. Review supported documents using the existing evidence controls. An independent super admin may instead record an in-person lodging verification. An ordinary admin needs submitted evidence; an administrator cannot review their own identity evidence.
5. Return to Manage Lodgings and approve publication once the requirements pass.
6. Reject a test stay with an explanation; an empty explanation should not submit. Check the Rejected tab.
7. Test a network failure, refresh/retry, large text and both themes. Change accounts while a confirmation is open and confirm it is disabled.
8. Confirm normal hosts/buyers cannot access the administrative screens or API. Deletion still follows the separate super-admin approval workflow.
