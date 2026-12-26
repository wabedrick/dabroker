# Paying for a stay with Flutterwave

A guest pays for a booking in the phone app once the host has confirmed it. The host receives the money after check-in. Everything is off until the steps under "Turning it on" are done.

## How it works

1. The booking page shows **Pay UGX …** when online payment is available. The amount is the total recorded when the booking was made. The app never sends an amount.
2. The server asks Flutterwave for a hosted payment page and the app opens it in a browser tab. Mobile money numbers, PINs and cards are typed on Flutterwave's page and never reach DaBroker. Flutterwave receives the guest's name, email, the amount and the accommodation name.
3. When the guest returns, the app asks the server to check. The server asks Flutterwave's API and marks the booking paid only if the reference, currency and exact amount match and the status is `successful`.
4. The host is told the booking is paid.

The same check runs when Flutterwave calls the webhook, and every ten minutes (`bookings:check-payments`) for pages opened in the last 48 hours, in case a webhook is lost. The app, the return page and the webhook body are never believed on their own.

| Endpoint | Purpose |
|---|---|
| `POST /api/v1/bookings/{id}/payment` | Guest only. Returns `checkout_url`, or null if already paid |
| `POST /api/v1/bookings/{id}/payment/verify` | Guest only. Checks with Flutterwave |
| `POST /api/v1/marketplace/webhooks/flutterwave` | Flutterwave's webhook, protected by the `verif-hash` header |
| `GET /payments/return` | Page shown in the browser after paying |

`GET /api/v1/bookings/{id}` includes `payment` with `status`, `can_pay`, `test`, `paid_at`, the payment deadline, the rules and what the viewer may do next.

## The rules

| Situation | What happens |
|---|---|
| Host confirms | The guest has 24 hours to pay, but never past check-in and never less than 2 hours. Unpaid bookings are then released. |
| Guest cancels 5 or more days before check-in | Full refund, less Flutterwave's fee |
| Guest cancels 1 to 5 days before | 50% refund, less Flutterwave's fee. The host keeps the other half, less commission. |
| Guest cancels later, or never arrives | No refund. The host is paid. |
| Host cancels | Full refund with no fee taken. The host is not paid. Staff hear about a host's second cancellation in 90 days. |
| Guest arrives | They tap **I have arrived**. The host is paid 24 hours later. |
| Guest does not tap it | The 24 hours start at the lodging's check-in time on the check-in date. |
| Guest reports a problem before the host is due to be paid | The payout is held until staff choose the refund. |

Details worth knowing:

- The rules are in `config/bookings.php`. Each booking keeps a copy from when it is confirmed, so later changes do not affect it.
- Bookings confirmed while online payment is off have no deadline and stay valid unpaid. If payment is switched off or Flutterwave cannot be reached, nothing is released.
- Money that arrives after a booking was cancelled or released is refunded in full.
- Hosts set each lodging's check-in time when adding or editing it, in the app or on the website. It is Kampala time and 14:00 unless changed. A booking keeps the time it had when it was confirmed.
- A host cannot complete a paid stay before the check-in date, because that would stop the guest cancelling.
- `bookings:settle` runs every ten minutes. It releases unpaid bookings and tells staff which payouts became due.

## Sending refunds and payouts

DaBroker works out the amounts but **never moves the money**. Staff with `marketplace.manage_billing` use **Admin → Payouts and refunds** on the website:

1. Send the refund or transfer in Flutterwave's dashboard.
2. Enter Flutterwave's reference on the page. The guest or host is then told it was sent.

The page marks new hosts (fewer than two payouts), test payments, and when payout details last changed. Check with the host before paying recently changed details. Staff cannot settle a stay they hosted or booked. Every view and decision is logged.

Hosts add a mobile money or bank account in the app under **Reservations → Payout details**. It is encrypted in the database with `APP_KEY`, and the host is notified of every change. Losing or replacing `APP_KEY` makes saved accounts unreadable.

| Endpoint | Purpose |
|---|---|
| `POST /api/v1/bookings/{id}/arrival` | Guest confirms arrival |
| `POST /api/v1/bookings/{id}/problem` | Guest reports a problem, once |
| `GET`, `PUT /api/v1/marketplace/payout-account` | Host's own payout details. The number is returned masked |
| `GET /api/v1/admin/marketplace/settlements` | Staff list: `view=open`, `upcoming` or `done` |
| `POST /api/v1/admin/marketplace/settlements/{id}/payout`, `/refund`, `/resolve` | Record a payout or refund, or decide a problem |

## Turning it on (test mode)

1. In the Flutterwave dashboard, stay in **Test Mode** and copy the v3 secret key (`FLWSECK_TEST-…`). Never put it in chat, the app or Git.
2. Under Settings → Webhooks, set the URL to `https://YOUR-API/api/v1/marketplace/webhooks/flutterwave`, enter a long random **secret hash**, and turn on webhook retries.
3. On the server, set these in `.env`. `APP_URL` must be the public HTTPS address.

   ```dotenv
   FLUTTERWAVE_SECRET_KEY=
   FLUTTERWAVE_WEBHOOK_HASH=
   FLUTTERWAVE_LIVE_ENABLED=false
   ```

4. Run `php artisan migrate` and `php artisan config:clear`. The scheduler must be running.
5. In the admin rollout page, turn on **accommodation payments** for Uganda. The booking's currency must be the market's active currency.
6. Confirm a booking and pay with a [Flutterwave test card](https://developer.flutterwave.com/docs/testing).

Test payments are recorded as `flutterwave_test` and labelled as tests in the app.

## Before taking real money

A live key is refused unless `FLUTTERWAVE_LIVE_ENABLED=true`. Settle these first:

- **Legal.** Confirm that DaBroker may hold guests' money for hosts, and which taxes and fees apply.
- **A real, small payment** by mobile money and by card, because test mode does not behave the same.

## Problems staff are told about

- **Payment needs review:** a successful transaction had the wrong amount or currency. The booking is not marked paid.
- **Booking paid twice:** two payment pages were both paid. Refund one in Flutterwave.
- **Refund to send:** a paid booking was cancelled, or money arrived after it was cancelled.
- **Problem with a stay:** a guest reported a problem and the payout is on hold.
- **Host payout ready** and **Host keeps cancelling.**

## Tests

`tests/Feature/BookingPaymentTest.php`, `tests/Feature/BookingSettlementTest.php` and `mobile_app/broker_app/test/features/bookings/booking_payment_test.dart`. They simulate Flutterwave using its documented responses. No real Flutterwave account has been used yet.
