# Payments and Google Play Billing

For the owner. Based on the code on 30 December 2026 and [Google's payments policy](https://support.google.com/googleplay/android-developer/answer/9858738): digital features sold in the app must use Play Billing; physical goods and services must not.

| What | In DaBroker today | Kind | Play Billing |
|---|---|---|---|
| Accommodation bookings | Paid online with Flutterwave, on its own page. Off until switched on | Real-world service | Not used. The policy does not name accommodation, so this is our reading of it |
| Booking deposits | None. A stay is paid in full | – | – |
| Buying property | No payment in the app. The sale is completed outside it | Real world | No |
| House rentals | No payment in the app | Real world | No |
| Auction bids | An offer, not a payment | Real world | No |
| Commission on stays | Taken from the host's payout. Off by default | Part of a real-world service | No |
| Owner plans (subscriptions) | Hidden and refused | **Digital** | **Required before selling in the app** |
| Extra boosts and featured listings | Hidden and refused | **Digital** | **Required before selling in the app** |
| Credits, tips, paid features | None | – | – |

## The first release

**The owner decided on 30 December 2026: no live payments.** The server controls this. The app and website ask it what is available and hide the rest, and the server also refuses direct requests.

| Setting on the server | First release | Off means |
|---|---|---|
| `FLUTTERWAVE_LIVE_ENABLED` | `false` (also the default) | No Pay button. A request to pay is refused. A test key is ignored in production. A confirmed booking has no payment deadline, so it is not cancelled for being unpaid |
| `MARKETPLACE_DIGITAL_PURCHASES_ENABLED` | `false` (also the default) | Plans, trials, boosts and promotions are hidden and refused, even if a staff rollout switch says otherwise |
| `MARKETPLACE_SANDBOX_BILLING`, `MARZPAY_SANDBOX_ENABLED` | `false` | No test checkout. Release builds of the app never show it anyway |

- **Existing records stay.** Bookings, payments, refunds, receipts and earlier plans can still be read.
- **Nothing becomes paid by itself.** A booking is marked paid only after Flutterwave's own server confirms the reference, currency and exact amount.
- **If payments are switched off while someone is paying**, the server still checks that payment, so the money is recorded and not lost.
- `production:check` fails if plans, test billing or a Flutterwave test key are set in production.

Tests: `BookingPaymentTest`, `DigitalPurchasesTest`; in the app `property_boost_test`, `owner_management_test`, `profile_screen_test`.

To start taking payments for stays later, follow [booking_payments.md](../booking_payments.md), then update the refund page, the Data safety form and the store text.

## If you decide to sell plans or boosts

That is a business decision to make first. The work would be:

1. Create the products in Play Console, and add Google's billing library to the app.
2. Verify each purchase on the server with Google before granting it, and handle renewals, refunds and cancellations.
3. Add a Google Play provider beside the existing ones, behind `MarketplacePaymentService`.
4. Allow for Google's service fee in the price.

Do not link from the Android app to a website where plans are sold unless Google's rules for Uganda allow it when you do this.
