# Email verification

Registration requires a unique, valid email address. Phone contact and country
code are optional. New accounts stay pending until the user enters the six digit
code delivered to their email. Verification records `email_verified_at`.

Registration, pending account sign-in, code resend, and password recovery use
Laravel's existing email transport. Users may still identify their account by
email or phone when signing in or recovering a password. A phone identifier is
resolved to the account email before sending or checking a code. Old SMS codes
cannot activate accounts. Accounts created without email need support to add an
email address before they can use these flows. Active accounts with unverified
email must verify it before signing in or accessing authenticated API routes,
including when an older token or browser session is still present.

Configure `MAIL_MAILER=smtp`, `MAIL_HOST`, `MAIL_PORT`, `MAIL_SCHEME`,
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
