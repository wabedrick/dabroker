<?php

return [
    'enforce_verification' => env('MARKETPLACE_ENFORCE_VERIFICATION', true),
    'valid_days' => (int) env('MARKETPLACE_VERIFICATION_VALID_DAYS', 365),
    'retention_days' => (int) env('MARKETPLACE_EVIDENCE_RETENTION_DAYS', 365),
    'booking_commission_enabled' => env('MARKETPLACE_BOOKING_COMMISSION_ENABLED', false),
    'owner_limits_enabled' => env('MARKETPLACE_OWNER_LIMITS_ENABLED', false),
    'evidence_disk' => env('MARKETPLACE_EVIDENCE_DISK', 'private'),
];
