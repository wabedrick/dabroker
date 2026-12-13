# Owner dashboard and inventory

The Flutter app now has **Profile → Owner dashboard**. Existing Profile shortcuts remain available.

The dashboard reads owner verification and the personal Uganda subscription independently. Each section can retry without blocking the other. The subscription card explicitly labels its scope; organization subscriptions remain available through the existing subscription account selector. Unknown or failed status requests do not imply verification or a free plan. Server roles gate dashboard access; the preferred role is not used as an authorization grant. Administrative reviews remain in the admin dashboard.

My Properties and My Lodgings use the pagination metadata returned by their existing APIs, rather than assuming that requesting 100 items returns all listings. Both screens provide pull-to-refresh, explicit load-more controls, cached rows during refresh, and retries. Refresh restarts pagination so deleting or editing a listing does not skip shifted rows. Results from superseded requests and disposed account providers are ignored. Inventory providers reset when the signed-in user changes.

Cards share theme-aware approval and availability labels, grouped prices with monthly/nightly units, bounded thumbnail decoding, and wrapping actions. Approval is not described as proof of public visibility. Existing property promotion, owner verification, optional evidence, editing, deletion confirmation, and eligible room management remain available. Lodging details, editing, evidence, rooms, and bookings remain accessible. Availability changes use existing authorized update endpoints; failed requests preserve the previous value.

This stage changes Flutter only. No migration or backend deployment is required for these dashboard changes. Earlier backend photo updates still require their documented deployment. No hosted data was modified during automated testing. No frame-rate improvement is claimed from widget tests or debug builds.

## Validation

- All 324 Flutter tests passed, including owner pagination, account switching, delayed reads after availability writes, promotion navigation, cancellation of deletion, and enlarged text in both themes.
- Targeted static analysis reported no errors or warnings. Informational notices remain for Flutter's Material import deprecation and the optional use of a super parameter.
- The Android ARM debug APK built successfully with the hosted staging API configuration. Its compiled contents include the new owner dashboard and inventory feed.
- No Android device was connected for installation or a physical-device smoke test during this stage.

## Local checks

From `mobile_app/broker_app`:

```powershell
flutter test test/core/auth/owner_access_test.dart test/features/marketplace/owner_listing_feed_test.dart test/features/marketplace/owner_listing_write_race_test.dart test/features/marketplace/owner_management_test.dart
```

Manual checks with a test owner account:

- Open Profile → Owner dashboard. Check verification and the **Personal account · Uganda** subscription label. Open each destination and return.
- Open My Properties and My Lodgings with enough listings for multiple API pages. Load more, pull to refresh, disconnect temporarily, retry, and confirm existing rows remain visible.
- Check All/Pending/Approved/Rejected property views. Edit a listing, return, and refresh to confirm its current review state.
- Open property actions: promotion remains limited to approved, available properties; land does not offer room management. Optional evidence and owner identity verification remain separate actions.
- Change availability on a test listing. On a failed request, confirm the previous label remains and a retry works.
- Confirm lodging rooms, bookings and editing still open. Check the full photo gallery through View listing.
- Cancel property deletion first; then delete only a disposable demo listing and confirm the list refreshes without skipping a page.
- Repeat in light and dark modes with larger system text. Sign out and switch owners; no previous owner's listings or status should remain.
- With a buyer account or as a guest, confirm the owner dashboard entry is absent and direct dashboard navigation does not fetch owner status. Admin and super-admin review privileges remain separate.
