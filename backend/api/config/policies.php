<?php

return [
    /*
    | Change this whenever the Terms or Community Guidelines change in a way
    | people must agree to again. Everyone is then asked before they next post.
    */
    'version' => '2026-12-29',

    // Refuses posting (listings, photos, messages, reviews) until the terms are accepted.
    'enforce' => (bool) env('POLICIES_ENFORCE', true),

    // Shown on the public legal pages and in the apps.
    'support_email' => env('SUPPORT_EMAIL') ?: env('MAIL_FROM_ADDRESS'),

    // How long payment, refund and payout records outlive a deleted account.
    'financial_retention_years' => (int) env('FINANCIAL_RETENTION_YEARS', 5),

    // Quoted content and notes in a closed report are erased after this long.
    'closed_report_retention_days' => (int) env('CLOSED_REPORT_RETENTION_DAYS', 365),
];
