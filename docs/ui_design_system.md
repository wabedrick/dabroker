# DaBroker Flutter design system

This document describes the implemented browse UI. See [premium_browse.md](premium_browse.md) for files, API contracts, deployment and testing.

## Theme and typography

The application theme is defined in `mobile_app/broker_app/lib/core/theme/app_theme.dart`: ivory pages, white cards, search bars and form fields, and dark surface variants. Deep green (`#06604D`) is the light theme's main action color; the dark theme uses pale green (`#9DE0C6`) with dark text. Amber is for small highlights such as rating stars. Do not take light surfaces from the seed color, because it tints them mint. `test/core/theme/theme_contrast_test.dart` checks the main color pairs reach 4.5:1. Profile → Appearance offers Light, Dark and System. Components should use `Theme.of(context).colorScheme` for surfaces, borders and secondary text.

The existing Flutter typography pairs DM Sans for body/UI text with DM Serif Display for app bar titles, display and headline styles. The serif has one weight, so never make it bold. Prices use DM Sans. Browse cards use a 19dp title, a 20dp price and body-sized facts. Support platform text scaling without fixed-height text containers. Verify actual text/background contrast for each usage; palette membership alone does not guarantee accessibility.

## Browse layout

- Mobile feeds use a single column, 16dp side padding and 20dp between cards. No tablet split view or two-column feed is implemented by this refresh.
- Headers are compact and float back into view. Search scrolls away; category chips stay pinned and scroll horizontally.
- Properties use All, For rent and For sale, with asset types in Filters. Lodgings use accommodation categories and exclude hostels/apartments.
- Both feeds use a floating Map button in the main action color. Owner creation tools remain in Profile’s management screens.
- Main navigation is Home, Explore, Saved, Bookings and Profile. Explore holds Properties, Lodgings and Auctions side by side (`ExploreSwitcher`), each keeping its own filters and scroll position. Saved, Bookings and Profile ask guests to sign in and then open the tab they chose. Back from any other tab returns to Home. Auctions also remain reachable from each property’s detail screen.
- Home (`marketplace_home_screen.dart`) shows the search card (Buy, Rent, Stay), the next step for a trip when there is one (an open payment, or a confirmed check-in within three days), sponsored properties, stays by rating, live auctions with a countdown, and the latest properties. Each section loads by itself, hides when empty and can be retried alone. Trips that are only saved on the phone never appear there, because they stay behind the screen lock. See [auctions_restoration.md](auctions_restoration.md) for behavior and deployment.

## Cards and controls

`BrowseListingCard` provides 4:3 swipeable photos, a themed placeholder/error state, 20dp corners and 16dp body padding. Save controls sit in the top right; photo counts sit in the top left and factual badges at the bottom of the photo. The text runs title, type and place, price with rating, then facts with icons under a thin line. “Verified owner” and “Superhost” badges carry an icon. Long titles/locations truncate after two lines; prices and facts can wrap.

Property facts depend on the asset. Verification badges describe owner identity, not inspection. Lodgings show actual review counts and explicitly qualified date totals. Browse prices use full grouped amounts, currency and a monthly/nightly period where applicable.

Filter chips are white with a thin border, and filled with the main action color when selected. `BrowseFilterChip`, `BrowseMapButton` and `SavedListingButton` use Material icons and controls. Save/map targets have at least 48dp dimensions. Filter sheets scroll when space or the keyboard constrains them.

## Loading, motion and feedback

`BrowseCardSkeleton` follows the shared photo/card geometry. Skeleton colors come from the current theme and animation stops with reduced motion enabled. Image fades are short and disabled for reduced motion; feed cards have no cascading entrance delay. Saves display progress and update only after server confirmation, with retry feedback on failure.

## Validation

Use the widget suite for narrow-screen and large-text layout regressions. Review real photos, both themes, screen-reader announcements, contrast and scrolling on physical devices before release. Existing components live in the application’s `lib/core/widgets` and feature folders; there is no separate design-system package or generated token pipeline.
