<?php

return [

    /*
    | Events are written to storage/logs/security-YYYY-MM-DD.log (the
    | `security` channel in logging.php, kept SECURITY_LOG_DAYS days, default 90).
    |
    | Super admins get an in-app and push alert when an event happens this many
    | times within the window. Each event alerts at most once per cooldown.
    | Admin roles being granted always alert, every time.
    */
    'alert_window_minutes' => (int) env('SECURITY_ALERT_WINDOW_MINUTES', 10),
    'alert_cooldown_minutes' => (int) env('SECURITY_ALERT_COOLDOWN_MINUTES', 60),
    'alert_thresholds' => [
        'auth.login_failed' => (int) env('SECURITY_ALERT_LOGIN_FAILURES', 50),
        'auth.account_locked' => (int) env('SECURITY_ALERT_ACCOUNTS_LOCKED', 5),
        'admin.sign_in_code_rejected' => (int) env('SECURITY_ALERT_ADMIN_CODES', 5),
        'webhook.signature_rejected' => (int) env('SECURITY_ALERT_BAD_WEBHOOKS', 5),
        'rate_limit.exceeded' => (int) env('SECURITY_ALERT_RATE_LIMITED', 200),
        'access.denied' => (int) env('SECURITY_ALERT_ACCESS_DENIED', 100),
    ],

    /*
    | The daily summary for super admins is sent at this local time, and only
    | when something was recorded in the previous 24 hours.
    */
    'digest_time' => env('SECURITY_DIGEST_TIME', '07:00'),
    'digest_timezone' => env('SECURITY_DIGEST_TIMEZONE', 'Africa/Kampala'),

    // Tells super admins, in the app, about unexpected server errors.
    'server_error_alerts' => (bool) env('SERVER_ERROR_ALERTS', true),

    // deploy/backup.sh updates this file after each backup that worked.
    'backup_marker' => env('BACKUP_MARKER') ?: storage_path('framework/last-backup'),

];
