# Paying for a stay with Flutterwave

A guest can pay for a booking in the phone app once the host has confirmed it. Payment is optional: a confirmed booking stays valid without it. Everything is off until the steps under "Turning it on" are done.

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

`GET /api/v1/bookings/{id}` includes `payment` with `status`, `can_pay`, `test` and `paid_at`.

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

- **Paying hosts.** All money goes to the DaBroker Flutterwave account. Nothing pays hosts yet.
- **Refunds.** There is no refund button and no published refund policy. When a paid booking is cancelled, admins and the guest are told that the refund needs review. An admin refunds it in Flutterwave's dashboard, and DaBroker continues to show the payment as paid.
- **Legal.** Confirm that DaBroker may hold guests' money for hosts, and which taxes and fees apply.
- **A real, small payment** by mobile money and by card, because test mode does not behave the same.

## Problems staff are told about

- **Payment needs review:** a successful transaction had the wrong amount or currency. The booking is not marked paid.
- **Booking paid twice:** two payment pages were both paid. Refund one in Flutterwave.
- **Refund to review:** a paid booking was cancelled, or money arrived after it was cancelled.

## Tests

`tests/Feature/BookingPaymentTest.php` and `mobile_app/broker_app/test/features/bookings/booking_payment_test.dart`. They simulate Flutterwave using its documented responses. No real Flutterwave account has been used yet.
