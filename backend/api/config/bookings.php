<?php

// Payment rules for stays. Each booking keeps a copy of "terms" from the moment
// it is confirmed, so changing these affects only bookings confirmed later.
return [
    'timezone' => env('BOOKING_TIMEZONE', 'Africa/Kampala'),
    'terms' => [
        // Local time, for lodgings whose host has not set one.
        'check_in_time' => '14:00',
        // The dates are released when a confirmed booking is not paid in time.
        'pay_within_hours' => 24,
        // Refunds when the guest cancels, by hours left before check-in.
        'full_refund_hours' => 120,
        'partial_refund_hours' => 24,
        'partial_refund_percent' => 50,
        // The host is paid this long after check-in. Guests can report a problem until then.
        'payout_after_hours' => 24,
    ],
    // Staff see a "new host" warning until this many payouts have been sent.
    'new_host_payouts' => 2,
    // Staff are told when a host cancels this many confirmed bookings within the period.
    'host_cancellation_alert' => ['count' => 2, 'days' => 90],
];
