<?php

return [
    // Test keys start with FLWSECK_TEST- and are ignored in production. A live key (FLWSECK-) is refused
    // unless live_enabled is also set, so a pasted key alone cannot charge anyone.
    'secret_key' => env('FLUTTERWAVE_SECRET_KEY'),
    'live_enabled' => (bool) env('FLUTTERWAVE_LIVE_ENABLED', false),
    // The "secret hash" entered beside the webhook URL in Flutterwave's dashboard.
    'webhook_hash' => env('FLUTTERWAVE_WEBHOOK_HASH'),
    // How long one checkout page stays open. Flutterwave allows at most 1440.
    'session_minutes' => 30,
];
