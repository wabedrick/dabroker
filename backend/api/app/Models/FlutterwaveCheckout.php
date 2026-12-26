<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class FlutterwaveCheckout extends Model
{
    protected $fillable = ['payment_id', 'tx_ref', 'link', 'expires_at', 'paid_at'];

    protected $casts = ['expires_at' => 'datetime', 'paid_at' => 'datetime'];

    public function payment(): BelongsTo
    {
        return $this->belongsTo(MarketplacePaymentIntent::class, 'payment_id');
    }
}
