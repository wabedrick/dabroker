# Email verification

Registration requires a unique, valid email address as well as the existing phone
contact field. With `OTP_ENABLED=true`, new accounts stay pending until the user
enters the six digit code delivered to their email. Verification records
`email_verified_at`; it does not verify the phone number.

Registration, pending account sign-in, code resend, and password recovery use
Laravel's existing email transport. Users may still identify their account by
email or phone when signing in or recovering a password. A phone identifier is
resolved to the account email before sending or checking a code. Old SMS codes
cannot activate accounts. Accounts created without email need support to add an
email address before they can use these flows.

Configure `MAIL_MAILER=smtp`, `MAIL_HOST`, `MAIL_PORT`, `MAIL_SCHEME`,
`MAIL_USERNAME`, `MAIL_PASSWORD`, `MAIL_FROM_ADDRESS`, and `MAIL_FROM_NAME` for
your SMTP service. A free SMTP account can be used within its sending limits;
authentication does not require an SMS subscription or a paid verification API.
Store mail credentials only in the runtime environment. The `log` and `array`
mail transports are for development/testing and do not deliver mail to inboxes.

`OTP_PROVIDER` controls the existing non-email contact channel, including
marketplace phone contact verification. Email codes always use the mail channel,
even when `OTP_PROVIDER=log` or `twilio`. Marketplace phone verification still
requires its configured provider; account email verification does not change it.

`OTP_TTL` and `OTP_MAX_ATTEMPTS` continue to control code expiry and failed
attempts. Codes are single use and resend replaces the previous code. A delivery
failure leaves registration pending and users can request another code.
`OTP_ENABLED=false` retains the existing development bypass without marking
either contact address verified. `OTP_HARDCODED_CODE`, if explicitly configured,
is accepted only in local/testing environments as before.

No database migration is required. Existing accounts and verification timestamps
are preserved; the required email rule applies to new registrations.
