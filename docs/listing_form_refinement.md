# Listing create/edit refinement

Both Flutter listing wizards share named steps, responsive Back/Next/save controls and draft protection. The existing five-step flow remains: type, location, details, photos, title/price. Back navigation returns to the previous step; leaving the first step asks before discarding changed text, selections or photos. An unchanged edit closes without a prompt. Drafts remain in memory while the form is open; this is not autosave or recovery after an app/device restart.

Lodgings now validates each step before advancing. Country/city and coordinate pairs, whole-number room/guest counts, description, title and nightly amount follow the existing backend requirements. Amounts must be finite; Lodgings preserves the backend's zero-rate allowance, while Properties still requires a positive price. Both accept correctly grouped amounts such as `175,000.50`; Properties retains K/M/B suffixes. New lodging currency defaults to UGX and existing currencies are retained. Editing a lodging preserves its amenities instead of sending an empty list.

Both forms recheck controller values on final submission because earlier pages may have been disposed. Property checks include the Uganda land minimum, coordinate pairs, and existing conditional asset/sale/rent/auction rules. Invalid submission returns to the relevant step and reveals its first invalid field. Per-step validation uses interaction mode and explicit validation after navigation, avoiding callbacks on disposed wizard fields.

Repeated step transitions and submissions are guarded. Inputs and back navigation are blocked while saving, a failed save keeps the entered values, and success retains the existing completion/navigation behavior. Async photo/map/date pickers check mounted state before updating the form. The shared draft listener passes the unchanged form as its child; no frame-time or FPS improvement is claimed for this functional stage.

Photo storage, cover selection, reordering and upload recovery are a separate next stage. In particular, this change does not make listing creation plus media uploads transactional or persist a draft across restarts. Backend listing fields, schema, approval rules and media services are unchanged; no backend migration or deployment is required.

## Local checks

All 289 Flutter tests passed, including 13 new wizard/parser cases. Static analysis reported no errors or warnings and four Material import deprecation notices. The hosted-staging Android debug build passed and was installed on the connected Samsung without clearing app data. The focused regression suite covers existing type-specific rules, required lodging fields, amenities/currency preservation, grouped amounts, offscreen validation, draft confirmation, duplicate saves, save failure/success, light/dark themes, large text and reduced motion. Automated tests use mocks and do not create hosted listings.

```powershell
cd mobile_app/broker_app
flutter test
```

Manual checklist:

1. Create a property and a lodging; leave mandatory details blank, then correct them. Confirm the correct step and error are shown.
2. Check land, bank-owned/auction and monthly rental fields; verify unrelated housing amenities do not appear for land.
3. Edit an existing lodging and confirm its amenities and currency remain unchanged. Enter a grouped price and save.
4. Navigate Back, keep editing at the discard prompt, then discard explicitly. Confirm cancelling the prompt keeps the entries.
5. Save once under slow connectivity; repeated taps and back navigation should not start another save. On failure, retry from the retained form.
6. Check both themes, larger text, reduced motion, photos and map picking. Install the updated Flutter build connected to the hosted backend.
