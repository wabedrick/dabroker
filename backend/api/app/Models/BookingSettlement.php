<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/**
 * Who receives the money of one paid booking.
 *
 * refund_status: none, due, sent. payout_status: none, pending, held, sent.
 */
class BookingSettlement extends Model
{
    use HasUuids;

    protected $guarded = ['id'];

    protected $casts = [
        'paid_minor' => 'integer', 'provider_fee_minor' => 'integer', 'refund_minor' => 'integer',
        'withheld_fee_minor' => 'integer', 'payout_minor' => 'integer', 'commission_minor' => 'integer',
        'refund_sent_at' => 'datetime', 'payout_due_at' => 'datetime', 'payout_announced_at' => 'datetime',
        'payout_sent_at' => 'datetime', 'problem_reported_at' => 'datetime', 'resolved_at' => 'datetime',
    ];

    public function uniqueIds(): array
    {
        return ['public_id'];
    }

    public function booking(): BelongsTo
    {
        return $this->belongsTo(Booking::class);
    }

    public function payment(): BelongsTo
    {
        return $this->belongsTo(MarketplacePaymentIntent::class, 'payment_id');
    }
}
