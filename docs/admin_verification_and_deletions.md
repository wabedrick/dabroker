# Owner verification and administrator controls

## How an owner requests verification

1. Sign in with an active, email-verified owner account.
2. Open **Profile → My owner verification** (also available from My Properties). On the website this is `/profile/verification`.
3. Check that the profile name matches the identity evidence. Add clear national ID/passport photos; the website also accepts PDFs. Submit 1–4 files, at most 5 MB each, and accept the current private evidence policy.
4. Submit and return here to refresh the decision. Pending/under-review requests remain visible; rejected requests show the reason and can be resubmitted with corrected evidence.
5. After approval, eligible pending properties are published within the owner's allowance. Subsequent properties reuse that owner approval. Property inspection/ownership reviews and lodging requirements remain separate.

## How an administrator reviews the owner

In Flutter, open **Profile → Admin Dashboard → Owner verification**. On the website, open **Admin → Owner verification** (`/admin/verifications`). The queue defaults to pending owner identity requests. Filters and pagination also expose ownership, organization and authorization cases.

The mobile **Admin Dashboard** card appears directly below the profile account header for assigned `admin` and `super_admin` roles. It does not require owner verification. Rebuild/install the current Flutter app to see this entry; if a role was granted after signing in, sign out and back in to refresh the account's roles.

Check the applicant's name, email, notes and evidence. Flutter displays private JPEG/PNG photos in memory with zoom. For PDFs, download/review them through authenticated web admin. Evidence access remains audited; no public evidence link is created. Reviewers cannot approve their own identity or affiliated organization cases.

Start review, approve, or reject with a reason. Approved reviews can be suspended with a reason. Approval and suspension retain their existing publication effects. Mobile approval requires acknowledging evidence review; ownership approval additionally requires location confirmation. Documented site-visit controls remain available in web admin.

## Administrator permissions

Opening **My owner verification** only submits documents and shows that account's own request status. It does not let an owner approve themselves or review other accounts. Review/approval is in the separate administrative queue.

| Action | Admin | Super admin |
| --- | --- | --- |
| Review owners, moderate listings, manage ordinary accounts | Yes | Yes |
| Promote an account to admin | No | Yes |
| Change an administrator's roles/status | No | Yes |
| Request ordinary user/property/lodging deletion | Yes | Yes |
| Approve/reject deletion requests | No | Yes |

All `/api/v1/admin/*` routes require an assigned `admin` or `super_admin` role, in addition to their existing permission checks and active-account authentication. A preferred-role label or mistakenly assigned direct permission alone cannot grant access. The same staff-role boundary applies to property moderation policy bypasses and billing refunds. Registration, profile edits and owner-capability requests cannot grant staff roles.

Flutter checks active staff roles before building any administrative screen or starting its requests. Profile and Properties header links use the same check. Web routing uses active assigned staff roles too. Client guards improve navigation; the backend remains the authority even if a stale client still displays an old role. Signing out and back in refreshes client role information.

To promote in Flutter: **Admin Dashboard → Manage Users → account menu → Promote to admin**. On the website: **Admin → Users → Promote to admin**. The target must be active and email-verified. Existing marketplace roles remain assigned. New admins inherit existing admin permissions, including owner verification. Promotion and deletion approval remain server-enforced super-admin operations, even if an ordinary admin has a directly assigned `admin.manage_admins` permission.

Self-banning, removing one's own super-admin role, requesting one's own deletion and deleting a super-admin account here are blocked. Ordinary admins cannot manage or request deletion of other administrators. Super admins can request deletion of another ordinary admin.

## Deletion requests

Use **Request deletion** on a user in Manage Users or a property/lodging in the admin listing screens. Enter a reason. Nothing is deleted at submission. Duplicate pending requests reuse the existing case.

Open **Admin Dashboard → Deletion requests**, or `/admin/deletion-requests`. All admins can see requests and decisions; only super admins can approve or reject. Approval asks for confirmation and removes the target in the same transaction as recording the decision. Rejection requires a reason and preserves the record. Decisions cannot be replayed; a new request can follow rejection.

Removal uses soft deletion. User deletion revokes Sanctum tokens, clears database sessions and remember-login access, and withdraws that account's properties/lodgings from publication. Existing bookings, payments, listings and audit references are retained. Deleted email addresses remain reserved by the existing unique constraint. This removes the account from active use; it is not a personal-data purge.

The old `DELETE /api/v1/admin/users/{id}` endpoint now requires a reason and returns **202**, creating a pending request. Staff cannot bypass approval through another owner's property deletion endpoint. Owners retain their own listing-removal controls.

## Backend deployment

The original deletion workflow introduced `2026_12_11_000001_add_moderation_deletion_requests.php`, adding `users.deleted_at` and the request table. The later role-boundary hardening introduces no additional migration. No database reset or reseeding is required. Deploy the backend before the updated clients:

```bash
cd /var/www/dabroker/dabroker/backend/api
git pull --ff-only origin main
composer install --no-dev --prefer-dist --optimize-autoloader
php artisan migrate --force
php artisan optimize:clear
php artisan config:cache
php artisan route:cache
php artisan view:cache
```

Reload your installed PHP-FPM service and rebuild/distribute Flutter and web. Existing seeded admin/super-admin roles are reused; no credentials or bootstrap administrator are created. No hosted accounts, listings or database were changed during implementation.

## Local smoke checks

1. Submit as a demo owner; confirm an ordinary user cannot read the admin queue or private evidence.
2. Approve as a separate admin; confirm pending and subsequent properties follow owner verification rules.
3. Promote an active, email-verified account as super admin. Confirm the new admin can review owners but cannot promote users, edit an admin or approve deletion.
4. Request user/property/lodging deletion. Confirm targets remain before approval and rejection preserves them.
5. Approve as super admin; confirm removal, retained decisions/audits, and revoked deleted-user access.
6. Check filters, pagination, both themes, larger text, failed-request retry and repeat-tap protection.

Automated checks use isolated SQLite and mocked Flutter HTTP. Live MySQL concurrency and physical-device checks remain deployment smoke tests.

Validation after role hardening: Laravel ran 313 tests with 2,146 assertions and one MySQL-only skip; Flutter passed all 155 tests; all 32 web tests and the TypeScript/Vite production build passed. The seven new backend boundary tests cover every admin route, mistakenly granted permissions, preferred-role spoofing and attempted self-promotion. Mobile tests also cover direct screen access and role revocation. Changed PHP files pass Pint, Flutter analysis has no errors/warnings (informational SDK/style notices only), and Git whitespace checks pass.

## Main implementation files

- Role boundaries: backend `RequireAdministrator.php`, `PropertyPolicy.php`, `MarketplaceRefundService.php` and admin route groups; Flutter `administration_access.dart`, `admin_access_denied.dart` and all admin screen entry checks; web `administrationAccess.ts` and the auth store. `AdministratorBoundaryTest.php` checks every admin route and forged/direct permission cases, while mobile/web regressions cover role-based visibility and denied navigation.
- Backend: `AdminUserController.php` enforces promotion/privileged-account rules; `DeletionRequestController.php`, `ModerationDeletionService.php` and `ModerationDeletionRequest.php` implement the approval queue. `User.php` adds soft deletion, `PropertyPolicy.php` closes staff deletion bypasses, and the additive migration creates its storage.
- Owner review: `MarketplaceVerificationController.php` and `MarketplaceVerification.php` add applicant details/type filters to the existing private review flow.
- Flutter: `admin_review_screen.dart` adds review/approval queues; `request_deletion_dialog.dart` collects reasons; admin dashboard, user management, property/lodging lists and repository/provider files expose the controls. `marketplace_verification_screen.dart` explains how to request verification.
- Web: `AdminUsers.tsx`, `AdminVerifications.tsx`, `AdminDeletionRequests.tsx`, `DeletionRequestButton.tsx`, property/lodging admin pages, dashboard/routes/API/types and `OwnerVerificationPage.tsx` expose matching workflows. Listing moderation also uses actual status fields, UUIDs and an unfiltered All tab.
- Tests: `backend/api/tests/Feature/Admin/AdministrationWorkflowTest.php`, Flutter `test/features/admin/admin_workflow_test.dart`, and the existing owner evidence-policy test cover permissions, review, promotion, deletion and consent behavior.
