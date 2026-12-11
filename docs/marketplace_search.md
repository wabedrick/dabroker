# Properties and Lodgings search

Both browse screens use `core/widgets/marketplace_search.dart` for a pinned search summary, integrated filter action, and a search sheet. The search and filter surfaces follow the active light/dark theme. No backend deployment or database migration is needed.

The sheet holds a draft until **Search properties** or **Search stays** is tapped. Closing it discards the draft. Property searches include Buy/Rent; lodging searches include dates and guests. The date calendar returns to the same sheet, retaining the other choices. Confirming a lodging search performs one load and preserves lodging type, currency, and budget. Clearing search removes destination/dates/guests while preserving the separate type and budget filters. The explicit **Reset search and filters** action clears all selections and immediately reloads the feed.

Name/keyword search uses the existing API text query. **Search an area** uses the existing native geocoding package and a 50 km radius. **Use my location** requests the existing location provider. Area lookup has a 10-second timeout and current-location lookup has a 20-second timeout. A failed lookup keeps the sheet open with a message and allows a keyword search instead. Selecting a new keyword clears the old coordinate search. Labels from a previous area search are shown only while their coordinates still match the active search.

The last five confirmed text searches are stored on the device using SharedPreferences, separately for Properties and Lodgings. **Clear history** removes that screen's history. No location coordinates are stored in history.

The original type, price, amenities, sorting, map, and auction controls remain accessible. Properties exposes type and budget shortcuts without a duplicate generic Filters chip. Lodgings exposes a nightly-budget shortcut alongside lodging types. Bank-owned properties remain sale-only when switching from Buy to Rent. Rent budgets are labelled per month; lodging budgets per night.

## Verification

From `mobile_app/broker_app`:

```powershell
flutter test test/core/widgets/marketplace_search_test.dart test/features/browse/premium_browse_test.dart
flutter analyze --no-pub --no-fatal-infos
flutter test --no-pub
```

Validated with Flutter 3.50.1 / Dart 3.14: all 164 Flutter tests passed, static analysis passed with no errors or warnings (142 informational notices remain), and `git diff --check` passed. The search tests cover draft cancellation, a single request on confirmation, retained budgets/types, bank-owned sale restrictions, reset, local history, location failure, date/guest drafts, both themes, and narrow screens with larger text.

On a device, check native location permission denial/retry and an area lookup such as Kampala. Open each search sheet, edit and close it, then confirm that only tapping Search changes the feed. For stays, choose dates, return to the sheet, change guests, and submit. Check that type/budget choices survive and that Clear search and Clear history work independently. Check both themes, keyboard visibility, and larger system text. Native GPS/geocoding availability still depends on the device and its connectivity.
