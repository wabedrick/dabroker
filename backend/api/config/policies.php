<?php

return [
    /*
    | Change this whenever the Terms or Community Guidelines change in a way
    | people must agree to again. Everyone is then asked before they next post.
    */
    'version' => '2026-12-30',

    /*
    | The owner sets this to the version above after reading the finished pages.
    | Until they match, and the details below are filled in, the policy pages say
    | they are being finalised and nobody is asked to agree to them.
    */
    'approved_version' => env('POLICIES_APPROVED_VERSION'),

    // Who runs DaBroker: a person, not a registered company. Confirmed by the owner on 30 December 2026.
    'legal_name' => env('LEGAL_NAME') ?: 'Wabwiire Edrick',
    // Shown when set. An independent operator may prefer not to publish a home address.
    'legal_address' => env('LEGAL_ADDRESS'),
    // The companies that host the server, store files and send email.
    'service_providers' => env('LEGAL_SERVICE_PROVIDERS'),

    // Refuses posting (listings, photos, messages, reviews) until the terms are accepted.
    'enforce' => (bool) env('POLICIES_ENFORCE', true),

    // Shown on the public pages and in the apps.
    'support_email' => env('SUPPORT_EMAIL'),

    // How long payment, refund and payout records outlive a deleted account.
    'financial_retention_years' => (int) env('FINANCIAL_RETENTION_YEARS', 5),

    // Quoted content and notes in a closed report are erased after this long.
    'closed_report_retention_days' => (int) env('CLOSED_REPORT_RETENTION_DAYS', 365),
];
