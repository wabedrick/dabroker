# Payments and Google Play Billing

For the owner. Based on the code on 29 December 2026 and [Google's payments policy](https://support.google.com/googleplay/android-developer/answer/9858738): digital features sold in the app must use Play Billing; physical goods and services must not.

| What | In DaBroker today | Kind | Play Billing |
|---|---|---|---|
| Accommodation bookings | Paid online with Flutterwave, on its own page. Off until switched on | Real-world service | Not used. The policy does not name accommodation, so this is our reading of it |
| Booking deposits | None. A stay is paid in full | – | – |
| Buying property | No payment in the app. The sale is completed outside it | Real world | No |
| House rentals | No payment in the app | Real world | No |
| Auction bids | An offer, not a payment | Real world | No |
| Commission on stays | Taken from the host's payout. Off by default | Part of a real-world service | No |
| Owner plans (subscriptions) | Shown, but cannot be bought. Checkout exists only in test builds | **Digital** | **Required before selling in the app** |
| Extra boosts and featured listings | Shown, but cannot be bought. Boosts included in a plan can be used | **Digital** | **Required before selling in the app** |
| Credits, tips, paid features | None | – | – |

## Result

Nothing in the release app needs Play Billing today, so no payment code was changed.

What keeps it so: release builds set `allowSandboxCheckout: kDebugMode`, and the server refuses test checkout outside development. `production:check` fails if test billing is on.

## If you decide to sell plans or boosts

That is a business decision to make first. The work would be:

1. Create the products in Play Console, and add Google's billing library to the app.
2. Verify each purchase on the server with Google before granting it, and handle renewals, refunds and cancellations.
3. Add a Google Play provider beside the existing ones, behind `MarketplacePaymentService`.
4. Allow for Google's service fee in the price.

Do not link from the Android app to a website where plans are sold unless Google's rules for Uganda allow it when you do this.
