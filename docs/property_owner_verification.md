# Property owner verification and automatic approval

Property publication uses one reusable, administrator-approved owner identity review. Email verification alone does not verify a property owner. This publication policy reuses existing identity decisions; the later administrator deletion workflow has its own additive migration. See [owner/admin steps and deployment](admin_verification_and_deletions.md).

## Rules

- An active owner with verified email and a matching, latest approved identity review is verified for Properties. That approval does not expire after the listing evidence validity period. A newer review, suspension or changed identity can invalidate it.
- A verified owner with property listing permission can create an approved property immediately. Required form fields, subscription listing allowances and organization authorization still apply.
- An unverified owner's new property remains pending. Approving that owner's identity releases their pending properties automatically, in creation order and within their allowance. Rejected properties and other owners' listings are untouched.
- Suspended owner verification returns their approved properties to pending. Records, images and optional property evidence remain intact.
- Owners cannot approve their own verification, and client-supplied flags cannot grant verification or approval.
- Verified owners can edit their approved listings and upload photos/rooms after creation. An automatic approval is recorded in moderation logs with the owner verification reference and has no individual property approver.
- Property ownership documents and physical inspections remain separate, optional review flows. Automatic publication does not manufacture an ownership review, `verified_at` date or inspection badge.
- Lodging verification requirements remain separate. Identity evidence can be updated voluntarily, including when another workflow needs current documents.

## Owner and admin interfaces

In Flutter, use **Profile > My owner verification**, or **My Properties > Verify owner account**. This is a personal submission/status screen, not an approval interface. Only an active administrator can review requests in **Admin Dashboard > Owner verification**. Once approved, the personal screen confirms that another owner review is not required. It also has a status refresh action. Per-property documents are labeled optional.

On the website, use **Profile > My owner verification** (`/profile/verification`). Upload 1–4 identity documents, accept the current private evidence policy and submit. The screen shows pending/approved status and polls for decisions. The admin reviews identity requests in the existing verification queue; existing private evidence access and audit rules apply.

The API `GET /api/v1/marketplace/verifications` includes `owner_verified`. Property creation and owner listing responses include owner identity checks and the actual publication status.

Administrators can now use **Flutter → Admin Dashboard → Owner verification**, or **Web → Admin → Owner verification**. The queue defaults to owner identity, shows applicant details, and supports filters and pagination. Private photo evidence can be previewed in Flutter; PDFs can be downloaded through authenticated web admin. Approval verifies the owner once and releases eligible pending properties.

## Flutter property approval returns HTTP 422

This is a publication requirement failure, rather than evidence that the reviewer lacks the administrator role. Both administrators and super administrators must satisfy the same owner-verification and listing-limit checks. The Flutter property approval dialog displays the server's validation messages instead of a raw Dio exception. A verification error offers **Review owner verification**, which opens that property's owner profile and latest identity submission. The owner name, email, optional phone, email verification status and linked property remain visible even when no documents have been submitted. Review the evidence, select the review confirmation and choose **Approve owner**. When returning, the property lists and dashboard counts refresh because owner approval can automatically publish eligible pending listings.

An active-listing-limit error displays the allowance message and does not offer an unrelated verification action. The property remains pending after any failed approval. Eligible properties can still be approved directly.

The focused view calls `GET /api/v1/admin/marketplace/verifications?property=<property-public-id>`. This administrator-only query resolves the owner on the server and returns only their latest identity case, regardless of old queue kind/status filters. It includes `owner_review` context and `can_review`; the unfiltered review queue retains its existing behavior. Decisions and private evidence still use the existing protected endpoints. No password, private storage path or unrelated owner's case is returned.

Under-review requests remain actionable. No submission, rejected/suspended requests, changed identity details, missing documents and expired evidence have explicit next steps. Regular admins require submitted identity documents; the separate in-person exception below is restricted to super admins. Admins can copy the displayed instructions without sending a message automatically. An administrator cannot review their own evidence. Previously verified owners retain their one-time verification even after old evidence reaches its retention limit.

Deploy the updated backend and Flutter app together. The focused profile itself added no migration, but the in-person method below requires one. Regression coverage includes exact owner selection beyond the first queue page, under-review approval by both staff roles, missing/stale evidence, self-review restrictions, non-staff access, light/dark themes and larger text.

## Super-admin in-person verification

From a property's **Review owner verification** screen, a super admin can choose **Verify owner in person** even without uploaded identity documents or a previous request. Enter a reason of 10–1000 characters and confirm the in-person identity review. Regular admins never see this option, and the API checks the assigned `super_admin` role independently of permissions. Self-verification remains blocked.

`POST /api/v1/admin/marketplace/properties/{property-public-id}/verify-owner-in-person` accepts `reason` and `in_person_confirmed`. It creates an approved reusable identity record with `verification_method=in_person`, the current identity fingerprint, reviewer and review time. Its `consent_version=not-applicable` avoids claiming that the owner uploaded documents or accepted an upload consent form. Existing evidence and older decisions remain intact. An `owner_verified_in_person` moderation log records the reviewer, reason, owner, originating property and superseded request. Retrying an already completed review creates no duplicate approval or audit event.

This verifies the owner account. It does not create a formal property inspection, ownership-document approval or public inspection badge. Email verification, active account status, listing permissions, organization authorization and listing allowances still apply. Eligible pending properties are automatically published through the existing publication service; later properties reuse the owner's approval. The document-review endpoint requires at least one identity document for either staff role; a document-free decision must use the explicit super-admin route.

Migration `2026_12_12_000001_add_verification_method_to_marketplace_verifications.php` adds the method field with `documents` as its default. On the Droplet:

```bash
cd /var/www/dabroker/dabroker/backend/api
git pull --ff-only origin main
php artisan migrate --force
php artisan optimize:clear
sudo systemctl reload php8.3-fpm
```

Rebuild/restart Flutter afterward. Test a super-admin review with no documents, missing reason/confirmation, a failed request and retry, an ordinary admin's direct API attempt, self-review, an email-unverified owner and an owner at their listing limit.

## Applying this to older pending listings

After the owner authorizes deployment, pull the updated backend and clear Laravel caches. Rebuild/distribute the mobile and web clients. No new schema migration is needed for this policy.

Owners already verified before deployment do not need to submit identity evidence again. Preview their pending listing candidates with:

```bash
php artisan properties:approve-verified-owners --dry-run
```

To publish eligible pending listings:

```bash
php artisan properties:approve-verified-owners
```

The command is additive and idempotent. It does not reset the database, delete listings, approve unverified owners or exceed existing allowances. Candidates blocked by listing permission, limits or organization authorization stay pending. It has not been run on the Droplet as part of this code change.

## Regression checklist

1. Create a property with an email-verified but identity-unverified seller: it remains pending.
2. Have a separate administrator approve the owner's identity: pending properties become approved without individual ownership reviews.
3. Create another property under the verified account: it is approved automatically and accepts follow-up photo uploads and edits.
4. Confirm optional inspection/ownership badges remain absent unless independently reviewed.
5. Reach the configured listing allowance: creation reports the limit rather than leaving a partially created listing.
6. Suspend owner verification: their publications become pending and new submissions are not auto-approved.
7. Confirm the backfill command's dry run changes nothing and repeated real runs do not duplicate approvals or records.
