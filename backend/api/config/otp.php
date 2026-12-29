<?php

return [
    'ttl' => (int) env('OTP_TTL', 300),
    'max_attempts' => (int) env('OTP_MAX_ATTEMPTS', 5),
    // Per address and purpose, from any network.
    'max_sends_per_hour' => (int) env('OTP_MAX_SENDS_PER_HOUR', 5),
    'max_failures_per_day' => (int) env('OTP_MAX_FAILURES_PER_DAY', 20),
    // Administrators also enter an emailed code to sign in. Turn off only to let
    // them in while email delivery is broken.
    'admin_login_code' => (bool) env('ADMIN_LOGIN_CODE', true),
    // How long an administrator may skip that code on a device they chose to
    // trust. 0 removes the choice and ignores devices trusted earlier.
    'admin_trusted_device_days' => (int) env('ADMIN_TRUSTED_DEVICE_DAYS', 7),
];
