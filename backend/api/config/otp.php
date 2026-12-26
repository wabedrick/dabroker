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
];
