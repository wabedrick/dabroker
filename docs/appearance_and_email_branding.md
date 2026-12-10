# Appearance, email branding and property contact layout

Mobile users can select **Light**, **Dark** or **System** under **Profile → Appearance**, including while signed out. The app saves the choice in `theme_mode` and restores it on launch; new installations default to light. Web users can select Light/Dark under Profile → Appearance, saved using the existing `dabroker-theme` key.

The property detail footer places the price above a wrapping group of favourite, WhatsApp (when available), Visit and Contact actions. Buttons keep their minimum touch targets and the footer can scroll vertically on short displays or with large text. The contact message sheet also scrolls when the keyboard reduces available space.

Verification and password-reset email subjects, sender display names and template branding use **DaBroker**. SMTP addresses and credentials are unchanged.

## Existing Droplet configuration

After pulling the backend changes, update these two entries in the Droplet's existing `backend/api/.env`:

```dotenv
APP_NAME=DaBroker
MAIL_FROM_NAME="DaBroker"
```

Do not replace the whole `.env` or change SMTP credentials. The application name also supplies Laravel's standard notification email header, signature and footer, so old environment values must be corrected for those messages.

From `backend/api`, refresh compiled configuration/views:

```sh
php artisan config:cache
php artisan view:clear
```

Reload the installed PHP-FPM service as usual. If queue workers process notification emails, restart them through the existing worker/supervisor process (`php artisan queue:restart`). No migration is introduced by these fixes.

Rebuild the Flutter app for theme selection and the contact layout; deploy the rebuilt web app for its theme selector. These changes have not been deployed to the Droplet automatically.

## Checks

- Switch both ways in Profile → Appearance, restart the app/browser and confirm the saved choice is restored. On Flutter, System follows device brightness.
- Request a registration code and password reset; confirm sender, subject, logo and footer say DaBroker. Check an inquiry notification after updating the environment names.
- Open a listing with a long UGX price and WhatsApp contact on a small phone. Verify all footer actions remain reachable at normal and enlarged text sizes, with and without a phone number. Open the contact form with the keyboard showing.

Automated coverage: backend email/auth tests; Flutter theme and contact-bar tests at 320/360/600 logical pixel widths, 1×/2× text and a short viewport; web saved-theme tests and production build.

Validation for this update: 32 backend email/auth tests passed (202 assertions), 13 Flutter theme/contact tests passed, and all 29 web tests plus the production build passed. Flutter analysis reported only the existing SDK Material import deprecations.
