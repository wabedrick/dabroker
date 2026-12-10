# Email verification

Registration requires a unique, valid email address. Phone contact and country
code are optional. New accounts stay pending until the user enters the six digit
code delivered to their email. Verification records `email_verified_at`.

Registration, code resend, and password recovery use Laravel's existing email
transport. Pending account sign-in returns `OTP_VERIFICATION_REQUIRED` immediately
without contacting SMTP or replacing the user's existing code. The verification
screen offers Resend Email when a new code is needed. Users may still identify their account by
email or phone when signing in or recovering a password. A phone identifier is
resolved to the account email before sending or checking a code. Old SMS codes
cannot activate accounts. Accounts created without email need support to add an
email address before they can use these flows. Active accounts with unverified
email must verify it before signing in or accessing authenticated API routes,
including when an older token or browser session is still present.

Configure `MAIL_MAILER=smtp`, `MAIL_HOST`, `MAIL_PORT`, `MAIL_SCHEME`, `MAIL_TIMEOUT`,
`MAIL_USERNAME`, `MAIL_PASSWORD`, `MAIL_FROM_ADDRESS`, and `MAIL_FROM_NAME` for
your SMTP service. A free SMTP account can be used within its sending limits;
authentication does not require an SMS subscription or a paid verification API.
Store mail credentials only in the runtime environment. The `log` and `array`
mail transports are for development/testing and do not deliver mail to inboxes.

The Twilio/SMS provider, log OTP provider, and their configuration have been
removed. Marketplace contact checks accept only `channel=email`; publication
uses the current email verification status together with the existing identity,
ownership, and organization checks. Phone verification is no longer required.

`OTP_TTL` and `OTP_MAX_ATTEMPTS` continue to control code expiry and failed
attempts. Codes are single use and resend replaces the previous code. A delivery
failure leaves registration pending and users can request another code.
The old `OTP_ENABLED` and `OTP_HARDCODED_CODE` settings no longer bypass email
verification. Codes are generated with `random_int`, stored as keyed digests,
bound to the email address and purpose, and consumed under a cache lock.

No database migration is required: the users table already has a unique email
index, nullable phone/country code columns, and `email_verified_at`. The nullable
email schema is retained for legacy accounts; all new registrations require
email. `phone_verified_at` and `marketplace_phone_proof` are deprecated historical
columns retained to avoid destroying data. They no longer grant verification.

## API

- `POST /api/v1/auth/register`: required `name`, `email`, `password`, and
  `password_confirmation`; optional `phone`, `country_code`, and existing profile
  fields. Returns a pending user and emails a code.
- `POST /api/v1/auth/email/verify`: `identifier`, `purpose=registration`, and a
  six digit `otp`. Activates a pending account and records email verification.
  Limited to five requests per minute.
- `POST /api/v1/auth/email/resend`: `identifier` and `purpose=registration`.
  Limited to three requests per minute. Use `purpose=password_reset` to resend a
  recovery code.
- The old `/auth/verify-otp` and `/auth/resend-otp` endpoints are removed. Release
  the updated Flutter and web clients together with this API change.
- Password recovery endpoints remain `/auth/password/forgot` and
  `/auth/password/reset`; both use the account email, including for a phone
  identifier.

Deployments must use a shared cache with atomic locks across application workers.
The default mail transport is SMTP. Set the credentials provided by your mail
service in the runtime environment; real inbox delivery requires those settings
and is not exercised by automated tests, which fake mail delivery.

## Flutter files changed in the final UI cleanup

| File | Change |
| --- | --- |
| `mobile_app/broker_app/lib/features/auth/screens/email_verification_screen.dart` | Replaces `otp_verification_screen.dart`; inbox/spam instructions, six digit entry, explicit Verify Email action, Resend Email, cleared inputs after resend, and layouts that fit small screens. |
| `mobile_app/broker_app/lib/features/auth/screens/register_screen.dart` | Requires a valid email, rejects malformed domains/local parts, permits blank phone contact, and opens the email screen. |
| `mobile_app/broker_app/lib/features/auth/screens/login_screen.dart` | Opens the renamed email screen when the account still needs verification. |
| `mobile_app/broker_app/lib/features/auth/screens/forgot_password_screen.dart` | Uses the email screen and email delivery wording for password recovery. |
| `mobile_app/broker_app/test/features/auth/registration_email_test.dart` | Checks missing/malformed email and registration without phone contact. |
| `mobile_app/broker_app/test/features/auth/email_verification_test.dart` | Checks instructions, explicit submission, resend/reset, errors, recovery, and small-screen layout. |
| `backend/api/.env.example` | Provides clearly labeled SMTP placeholders without credentials. |
| `docs/email_verification.md` | Records the API contract, file walkthrough, and local checks. |

There are no SMS SDK dependencies in the Flutter or Composer manifests/lockfiles
to remove. The earlier backend cleanup removed the custom Twilio and log OTP
adapters and their provider abstraction. Firebase Messaging remains in use for
push notifications.

## Local testing checklist

1. In `backend/api/.env`, use your local MySQL database and configure the SMTP
   values listed above using an inbox-delivering provider and an allowed sender
   address. Replace the example username/password; do not copy them as real
   credentials. For a local single-server test, `CACHE_STORE=file` supports the
   code cache and locks. Keep runtime credentials out of Git.
2. From `backend/api`, run `php artisan config:clear`, then
   `php artisan serve --host=0.0.0.0 --port=8000`. This change needs no new database
   migration. A new development database still needs the project's existing
   migrations; do not reset an existing database to test registration.
3. From `mobile_app/broker_app`, run:

   ```powershell
   flutter run --dart-define=APP_ENV=local --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1
   ```

   `10.0.2.2` reaches the host from an Android emulator. Use `127.0.0.1` for a
   desktop target or the computer's LAN IP for a physical phone on the same
   network. The phone must be able to reach port 8000.
4. Submit registration with missing email and malformed values such as
   `alice@.example.com`: the form should reject them. Register with a new email,
   matching passwords of at least ten characters, and a blank phone field. The
   account should remain pending and show Email Verification. Check inbox/spam.
5. Try signing in before verification: account access should remain blocked.
   Enter an incorrect code: the verification screen should show an error. Enter
   the emailed code and tap Verify Email: it should return to sign-in. Confirm
   `users.status=active`, `email_verified_at` is set, and `phone` is null, then sign
   in successfully. A reused code should fail through the verification API.
6. For another pending account, enter a partial code and tap Resend Email. Inputs
   should clear after success; use the latest email's code. A code older than
   `OTP_TTL` (300 seconds by default) must fail. More than three resend requests
   in one minute should show a rate limit error. Wait a minute before retrying.
7. Check duplicate email rejection and password recovery: recovery sends email,
   opens the same email code screen, then continues to password reset.

Run automated checks from their respective project directories:

```powershell
# backend/api; phpunit.xml uses an in-memory SQLite test database and fake mail
php vendor/bin/phpunit tests/Feature/Auth

# mobile_app/broker_app
flutter test test/features/auth
flutter analyze --no-fatal-infos lib/features/auth test/features/auth
```

Automated checks do not establish whether your SMTP credentials deliver real
email. Steps 4–7 provide that end-to-end check with your configured provider.

## Hosted API still reports that phone is required

A duplicate email with omitted, null, or empty phone contact must return an email
validation error only. Flutter omits empty phone contact from the request and
displays the backend validation messages. Do not suppress a phone error in the
client to work around an older server's registration rules.

The optional phone rule is in
`backend/api/app/Http/Requests/Auth/RegisterRequest.php`. GitHub pushes and CI
checks do not automatically update a Droplet's running Laravel application.

For Nginx/PHP-FPM, inspect the application directory that the active Nginx site
actually serves. In that checkout, check the running revision with
`git rev-parse --short HEAD` and confirm `php artisan route:list --path=auth/email`
lists the new email verification endpoints. Confirm that `RegisterRequest` uses
`nullable` for phone. If the checkout is current but HTTP still runs old rules,
check the Nginx document root and the PHP-FPM pool, release symlink, and OPcache.
An approved deployment must update the served application, rebuild the Laravel
configuration/route caches as appropriate, and reload the correct PHP-FPM service.
Changing SMTP settings or the phone column alone does not change validation.

Production deployment requires separate owner approval. The regression checks
for this specific issue are in `EmailVerificationTest` and
`auth_repository_test.dart`. They do not need production accounts or credentials.

## Login waits and then reports a network timeout

Unverified login previously sent email synchronously before returning its
verification-required response. A stalled SMTP connection could exceed Flutter's
45-second receive timeout. Login now returns the verification requirement without
email delivery. Registration, recovery, and Resend Email still send mail and can
report a delivery failure. SMTP has an explicit `MAIL_TIMEOUT=10` socket timeout
by default, instead of relying on PHP's socket timeout. It applies to socket
operations, not an overall deadline for an entire SMTP conversation.

On DigitalOcean, SMTP networking needs separate attention:

- DigitalOcean documents that Droplets block SMTP ports 25, 465, and 587:
  [SMTP restrictions](https://docs.digitalocean.com/support/why-is-smtp-blocked/).
- Brevo supports SMTP port 2525 when port 587 is blocked:
  [supported ports](https://help.brevo.com/hc/en-us/articles/10905415650322-Which-SMTP-port-should-I-use-Port-587-465-or-2525).
- Resend supports port 2587 for SMTP with STARTTLS:
  [SMTP ports](https://resend.com/changelog/smtp-service).

Use an alternate port only if your chosen provider supports it, and configure
that provider's host, SMTP credentials, and allowed sender together. Changing a
Gmail SMTP configuration to port 2525 does not make Gmail support that port.
Laravel also supports HTTPS mail transports, which require their corresponding
provider integration. A shorter timeout alone cannot make a blocked port deliver
mail.

On the Droplet, check connectivity without sending email or revealing credentials:

```bash
php artisan tinker --execute='$mail = config("mail.mailers.smtp"); $socket = @fsockopen($mail["host"], (int) $mail["port"], $errorCode, $errorMessage, 5); dump(["smtp_connected" => (bool) $socket]); if ($socket) { fclose($socket); }'
```

This tests TCP connectivity only, not TLS, authentication, sender approval, or
inbox delivery. After an approved server update or mail configuration change,
refresh Laravel's configuration cache and reload the PHP-FPM service used by
Nginx. No database migration is needed for this timeout fix.
