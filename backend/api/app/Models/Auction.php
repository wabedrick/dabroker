<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\SoftDeletes;
use Illuminate\Support\Str;

class Auction extends Model
{
    use SoftDeletes;

    private const MAX_BID_MULTIPLE = 10;

    protected $fillable = [
        'public_id',
        'property_id',
        'seller_id',
        'currency',
        'start_time',
        'end_time',
        'starting_price',
        'reserve_price',
        'current_price',
        'status',
        'winning_bid_id',
    ];

    protected $casts = [
        'start_time' => 'datetime',
        'end_time' => 'datetime',
        'starting_price' => 'decimal:2',
        'reserve_price' => 'decimal:2',
        'current_price' => 'decimal:2',
    ];

    protected static function booted(): void
    {
        static::creating(function (Auction $auction): void {
            $auction->public_id ??= (string) Str::uuid();
            // Bids keep the currency they were placed in, whatever happens to the listing.
            $auction->currency ??= strtoupper($auction->property?->currency ?? 'UGX');
        });
    }

    public function bidIncrement(): string
    {
        return strtoupper($this->currency) === 'UGX' ? '1000.00' : '1.00';
    }

    public function effectivePrice(): string
    {
        $price = (string) $this->starting_price;
        foreach ([$this->current_price, $this->highestBid?->amount] as $value) {
            if ($value !== null && bccomp((string) $value, $price, 2) > 0) {
                $price = (string) $value;
            }
        }

        return $price;
    }

    public function minimumNextBid(): string
    {
        return bcadd($this->effectivePrice(), $this->bidIncrement(), 2);
    }

    /**
     * The most this person may bid: ten times what the auction or the listing
     * is worth so far. Their own bids do not raise it, so one account cannot
     * climb to an absurd price and shut everyone else out.
     */
    public function maximumBidFor(User $bidder): string
    {
        $basis = (string) $this->starting_price;
        $candidates = [$this->minimumBidIgnoring($bidder)];
        if (strtoupper((string) $this->property?->currency) === strtoupper($this->currency)) {
            $candidates[] = (string) $this->property->price;
        }
        foreach ($candidates as $candidate) {
            $basis = bccomp($candidate, $basis, 2) > 0 ? $candidate : $basis;
        }

        return bcmul($basis, (string) self::MAX_BID_MULTIPLE, 2);
    }

    private function minimumBidIgnoring(User $bidder): string
    {
        $others = (string) ($this->bids()->where('user_id', '!=', $bidder->id)->max('amount') ?? '0');
        $base = bccomp($others, (string) $this->starting_price, 2) > 0 ? $others : (string) $this->starting_price;

        return bcadd($base, $this->bidIncrement(), 2);
    }

    /** Auctions taking bids now, including one whose status has not been refreshed yet. */
    public function scopeRunning(Builder $query): Builder
    {
        return $query->whereIn('status', ['scheduled', 'active'])
            ->where('start_time', '<=', now())->where('end_time', '>', now());
    }

    public function property()
    {
        return $this->belongsTo(Property::class);
    }

    public function seller()
    {
        return $this->belongsTo(User::class, 'seller_id');
    }

    public function bids()
    {
        return $this->hasMany(Bid::class);
    }

    public function highestBid()
    {
        return $this->hasOne(Bid::class)->latest('amount');
    }
}
