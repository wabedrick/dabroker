<?php

return [
    'sandbox_enabled' => env('MARZPAY_SANDBOX_ENABLED', false),
    // MarzPay selects sandbox using the BUSINESS setting, not a separate API host.
    'sandbox_account_confirmed' => env('MARZPAY_SANDBOX_ACCOUNT_CONFIRMED', false),
    'api_key' => env('MARZPAY_API_KEY'),
    'api_secret' => env('MARZPAY_API_SECRET'),
    'webhook_secret' => env('MARZPAY_WEBHOOK_SECRET'),
    'callback_url' => env('MARZPAY_CALLBACK_URL'),
];
