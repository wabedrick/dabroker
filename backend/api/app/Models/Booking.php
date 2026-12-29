<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Support\Str;

class Booking extends Model
{
    use HasFactory;

    /**
     * Relations a booking list needs to show each lodging without one extra
     * query per booking (rating summary, ownership review, organization, room gallery).
     *
     * @return array<int|string, mixed>
     */
    public static function lodgingSummaryRelations(): array
    {
        return [
            'lodging' => fn ($lodging) => $lodging->withAvg('ratings as average_rating', 'rating')->withCount('ratings'),
            'lodging.ownershipReview',
            'lodging.propertyOrganization',
            'lodgingRoom.media',
        ];
    }

    protected $fillable = [
        'public_id',
        'user_id',
        'lodging_id',
        'lodging_room_id',
        'check_in',
        'check_out',
        'guests_count',
        'rooms_count',
        'total_price',
        'price_currency',
        'commission_basis_points',
        'commission_amount',
        'status',
        'notes',
        'confirmed_at',
        'cancelled_at',
        'payment_terms',
        'payment_due_at',
        'arrived_at',
    ];

    protected $casts = [
        'check_in' => 'date',
        'check_out' => 'date',
        'total_price' => 'decimal:2',
        'commission_amount' => 'decimal:2',
        'commission_basis_points' => 'integer',
        'guests_count' => 'integer',
        'confirmed_at' => 'datetime',
        'cancelled_at' => 'datetime',
        'payment_terms' => 'array',
        'payment_due_at' => 'datetime',
        'arrived_at' => 'datetime',
    ];

    protected static function booted(): void
    {
        static::creating(function (Booking $booking): void {
            $booking->public_id ??= (string) Str::uuid();
        });
    }

    public function getRouteKeyName(): string
    {
        return 'public_id';
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class)->withTrashed();
    }

    public function lodging(): BelongsTo
    {
        return $this->belongsTo(Lodging::class);
    }

    public function scopeManagedBy(\Illuminate\Database\Eloquent\Builder $query, int $hostId): \Illuminate\Database\Eloquent\Builder
    {
        return $query->whereHas('lodging', fn ($lodging) => $lodging->where('host_id', $hostId)
            ->where(fn ($owner) => $owner->whereNull('property_organization_id')->orWhereIn('property_organization_id',
                PropertyOrganization::authorizedFor($hostId)->select('id'))));
    }

    public function payment(): \Illuminate\Database\Eloquent\Relations\HasOne
    {
        return $this->hasOne(MarketplacePaymentIntent::class);
    }

    public function settlement(): \Illuminate\Database\Eloquent\Relations\HasOne
    {
        return $this->hasOne(BookingSettlement::class);
    }

    public function lodgingRoom(): BelongsTo
    {
        return $this->belongsTo(LodgingRoom::class);
    }
}
