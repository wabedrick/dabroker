<?php

namespace App\Models;

use App\Models\Traits\Rateable;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\SoftDeletes;
use Illuminate\Support\Str;
use Laravel\Scout\Searchable;
use Spatie\MediaLibrary\HasMedia;
use Spatie\MediaLibrary\InteractsWithMedia;
use Spatie\MediaLibrary\MediaCollections\Models\Media;

class Lodging extends Model implements HasMedia
{
    use HasFactory, InteractsWithMedia, Rateable, Searchable, SoftDeletes;

    public const TYPES = ['hotel', 'guest_house', 'lodge', 'resort', 'villa', 'cabin', 'campsite', 'bnb'];

    public const PROPERTY_ONLY_TYPES = ['hostel', 'hostels', 'apartment', 'apartments', 'furnished_apartment', 'furnished-apartment'];

    protected $fillable = [
        'property_organization_id',
        'public_id',
        'host_id',
        'title',
        'slug',
        'type',
        'status',
        'is_available',
        'price_per_night',
        'currency',
        'max_guests',
        'check_in_time',
        'total_rooms',
        'description',
        'address',
        'city',
        'state',
        'country',
        'postal_code',
        'latitude',
        'longitude',
        'amenities',
        'rules',
        'metadata',
        'published_at',
        'approved_at',
        'approved_by',
        'rejection_reason',
    ];

    protected $casts = [
        'price_per_night' => 'decimal:2',
        'latitude' => 'decimal:7',
        'is_available' => 'boolean',
        'longitude' => 'decimal:7',
        'amenities' => 'array',
        'rules' => 'array',
        'metadata' => 'array',
        'published_at' => 'datetime',
        'approved_at' => 'datetime',
        'max_guests' => 'integer',
    ];

    protected static function booted(): void
    {
        static::creating(function (Lodging $lodging): void {
            $lodging->public_id ??= (string) Str::uuid();
            $lodging->slug ??= Str::slug(Str::limit($lodging->title, 60).'-'.Str::random(6));
        });
    }

    public function propertyOrganization()
    {
        return $this->belongsTo(PropertyOrganization::class);
    }

    public function ownershipReview()
    {
        return $this->hasOne(MarketplaceVerification::class)->ofMany(['id' => 'max'],
            fn ($query) => $query->where('kind', 'ownership'));
    }

    public function getRouteKeyName(): string
    {
        return 'public_id';
    }

    public function favoritedBy()
    {
        return $this->belongsToMany(User::class, 'lodging_favorites')->withTimestamps();
    }

    public function host(): BelongsTo
    {
        return $this->belongsTo(User::class, 'host_id');
    }

    public function approver(): BelongsTo
    {
        return $this->belongsTo(User::class, 'approved_by');
    }

    public function availability(): HasMany
    {
        return $this->hasMany(LodgingAvailability::class);
    }

    public function bookings(): HasMany
    {
        return $this->hasMany(Booking::class);
    }

    public function rooms(): HasMany
    {
        return $this->hasMany(LodgingRoom::class);
    }

    public function scopeApproved($query)
    {
        return $query->where('status', 'approved');
    }

    /** When guests may arrive, as local "HH:MM". */
    public function checkInTime(): string
    {
        return $this->check_in_time ?? config('bookings.terms.check_in_time');
    }

    /** Approved, switched on by the host, and booked as a lodging rather than listed as a property. */
    public function acceptsGuests(): bool
    {
        return $this->status === 'approved' && $this->is_available
            && ! in_array($this->type, self::PROPERTY_ONLY_TYPES, true);
    }

    public function shouldBeSearchable(): bool
    {
        return $this->status === 'approved' && ! in_array($this->type, self::PROPERTY_ONLY_TYPES, true);
    }

    public function toSearchableArray(): array
    {
        return [
            'id' => $this->id,
            'public_id' => $this->public_id,
            'title' => $this->title,
            'type' => $this->type,
            'city' => $this->city,
            'state' => $this->state,
            'country' => $this->country,
            'price_per_night' => $this->price_per_night,
            'currency' => $this->currency,
            'amenities' => $this->amenities,
            'description' => $this->description,
        ];
    }

    public function registerMediaCollections(): void
    {
        $this
            ->addMediaCollection('gallery')
            ->useFallbackUrl(asset('images/placeholders/lodging.jpg'))
            ->useDisk(config('photos.disk', 'public'));
    }

    public function registerMediaConversions(?Media $media = null): void
    {
        // Conversions disabled to prevent synchronous processing timeouts
        // $this
        //     ->addMediaConversion('thumb')
        //     ->width(400)
        //     ->height(300)
        //     ->sharpen(10)
        //     ->format('webp')
        //     ->performOnCollections('gallery');

        // $this
        //     ->addMediaConversion('preview')
        //     ->width(1280)
        //     ->height(720)
        //     ->format('webp')
        //     ->performOnCollections('gallery');
    }
}
