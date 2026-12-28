# Premium property and lodging details

This Flutter stage extends the browse redesign in [premium_browse.md](premium_browse.md). It uses the existing API; it adds no backend migration and enables no payments.

## Changes

- Property and lodging pages share `ListingDetailScaffold`. The photo runs to the top of the screen under round back, save and menu buttons; once it scrolls away, an ordinary bar with the listing's title takes over. The clock is white over a photo and follows the theme otherwise.
- The price appears once, in the bottom bar that is always on screen. Lodging hosts have no bottom bar, so their page shows it under the title.
- Each page has one save heart, at the top right.
- Section titles use DM Serif Display (`headlineSmall`) through `ListingDetailSection`, here and on the room, auction and booking pages.
- Shared photo galleries (4:3, or slightly taller behind the clock on property and lodging pages) with an accurate swipe counter, a working full-screen viewer, pinch-to-zoom, close controls and themed missing/error states. Image fades respect reduced motion.
- Consistent detail headings, clear currency/price periods, location and evidence-specific verification badges. Facts and long prices wrap instead of competing for horizontal space.
- Owner actions move into a compact menu: property boosts, availability, edit/delete; lodging availability, room management and edit/delete. Existing delete confirmation and property reporting remain.
- Property details distinguish bank-owned land from housing, hide backend presentation flags and inappropriate land facts/amenities, preserve fractional asking prices, and show meaningful pricing/history values without empty placeholders.
- Price history, nearby places, tours and similar-property comparisons remain accessible. Recommendation cards and comparison actions no longer depend on a fixed short carousel height.
- Lodgings separate room selection, amenities, house rules, location, host and real reviews. Room cards use their own currency and rate. Review cards grow with text and have retry feedback.
- Both detail screens use the persistent account save system. The lodging reservation bar occupies bottom navigation space, so it cannot cover the page’s final content; it scrolls internally when very large text or a short screen constrains space.
- The booking sheet retains its existing API flow. Its estimate is nightly rate × nights × rooms in the chosen room’s currency. The previous hard-coded 10% frontend surcharge is removed because `BookingQuoteService` does not add it to the guest’s total. The preview is explicitly an estimate; Laravel validates the actual booking price and inventory at submission.
- Booking date availability now survives sheet rebuilds, stale/closed-sheet availability responses are ignored, checkout must follow check-in, and duplicate taps are disabled while submitting. A failed booking leaves the sheet available for retry. Closing the sheet during a request does not pop the detail route later.

## Files

Under `mobile_app/broker_app/`:

| Area | Files |
| --- | --- |
| Page frame with floating buttons | `lib/core/widgets/listing_detail_scaffold.dart` |
| Shared gallery | `lib/core/widgets/listing_detail_gallery.dart` |
| Headers, facts, sections and amenities | `lib/core/widgets/listing_detail_widgets.dart` |
| Property details and management menu | `lib/features/properties/screens/property_detail_screen.dart` |
| Property history, recommendations and supporting sections | `lib/features/properties/widgets/property_detail_widgets.dart` |
| Lodging details and booking sheet | `lib/features/lodgings/screens/lodging_detail_screen.dart` |
| Rooms, reviews and estimate | `lib/features/lodgings/widgets/lodging_detail_sections.dart` |
| Reservation bar | `lib/features/lodgings/widgets/lodging_reservation_bar.dart` |
| Regression tests | `test/features/details/premium_detail_test.dart`, `listing_detail_frame_test.dart` |

## Local verification

```bash
cd mobile_app/broker_app
flutter test test/features/details/premium_detail_test.dart
flutter test
flutter analyze --no-fatal-infos
```

Tests cover narrow screens, light/dark themes, double-sized text, bank-owned land facts, precise prices, swipe/full-screen gallery interactions, reservation availability/estimates, price history and comparison actions, owner menus and delete cancellation, and reservation submission through mocked API calls. Backend/database/payment services are unchanged by this stage.

Local widget renders use controlled fixtures and placeholder photos. They do not establish device scrolling performance, external image/map availability, or live booking behavior.

## Device checklist

1. Rebuild/install Flutter; hot reload alone may retain old widget state. The backend must already include the previous saved-lodgings migration/API, but this stage adds no new deployment command.
2. Open sale/rental houses, land and bank-owned properties. Check full prices, asset-specific facts, verification wording, owner contact, viewing requests and reporting.
3. Swipe listing photos, open full screen, zoom and close. Test a listing without photos and an image that fails to download.
4. Open a lodging, inspect room prices/rules/reviews, save it, and confirm the heart agrees with Browse and Saved listings.
5. Reserve as a test guest: choose future dates, rooms and guests; compare the estimate to the server-created booking. Change dates rapidly and test a failed request/retry.
6. Sign in as an owner and check availability, room management, editing and the cancel path on delete confirmation. Property boosts remain in the owner menu.
7. Repeat in both themes, with large system text, a short/small phone and the keyboard open. Test real map tiles, TalkBack/VoiceOver and physical-device performance before release.
