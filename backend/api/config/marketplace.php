<?php

return [
    'sandbox_billing' => env('MARKETPLACE_SANDBOX_BILLING', false),
    // Plans, listing promotions and other things used inside the app. Google Play requires
    // its own billing for these, which is not built, so nobody can buy or start one while
    // this is off, whatever the feature flags in the database say.
    'digital_purchases_enabled' => (bool) env('MARKETPLACE_DIGITAL_PURCHASES_ENABLED', false),
    'mock_webhook_secret' => env('MARKETPLACE_MOCK_WEBHOOK_SECRET'),
    'consent_version' => env('MARKETPLACE_EVIDENCE_CONSENT_VERSION', 'v1'),
    'enforce_verification' => env('MARKETPLACE_ENFORCE_VERIFICATION', true),
    'valid_days' => (int) env('MARKETPLACE_VERIFICATION_VALID_DAYS', 365),
    'retention_days' => (int) env('MARKETPLACE_EVIDENCE_RETENTION_DAYS', 365),
    'booking_commission_enabled' => env('MARKETPLACE_BOOKING_COMMISSION_ENABLED', false),
    'owner_limits_enabled' => env('MARKETPLACE_OWNER_LIMITS_ENABLED', false),
    'evidence_disk' => env('MARKETPLACE_EVIDENCE_DISK', 'private'),

    // Requests per minute on the public browse endpoints. Signed-in people are
    // counted per account. Guests are counted per IP address, with more room,
    // because mobile carriers put many customers behind one address.
    'browse_per_minute_user' => (int) env('BROWSE_PER_MINUTE_USER', 240),
    'browse_per_minute_guest' => (int) env('BROWSE_PER_MINUTE_GUEST', 600),
    // Host and owner management routes, per account. Writes include photo uploads.
    'manage_reads_per_minute' => (int) env('MANAGE_READS_PER_MINUTE', 240),
    'manage_writes_per_minute' => (int) env('MANAGE_WRITES_PER_MINUTE', 120),
];
