<?php

namespace App\Models;

use App\Enums\PropertyStatus;
use App\Models\Pivots\PropertyFavoritePivot;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;
use Illuminate\Database\Eloquent\SoftDeletes;
use Illuminate\Support\Str;
use Laravel\Scout\Searchable;
use Spatie\MediaLibrary\HasMedia;
use Spatie\MediaLibrary\InteractsWithMedia;
use Spatie\MediaLibrary\MediaCollections\Models\Media;

class Property extends Model implements HasMedia
{
    use HasFactory;
    use InteractsWithMedia;
    use Searchable;
    use SoftDeletes;

    public function promotions() { return $this->hasMany(ListingPromotion::class); }

    protected $fillable = [
        'property_organization_id',
        'public_id',
        'owner_id',
        'title',
        'slug',
        'type',
        'category',
        'status',
        'is_available',
        'price',
        'currency',
        'size',
        'size_unit',
        'house_age',
        'address',
        'city',
        'state',
        'country',
        'postal_code',
        'latitude',
        'longitude',
        'amenities',
        'metadata',
        'description',
        'published_at',
        'approved_at',
        'approved_by',
        'rejection_reason',
        'available_from',
        'video_url',
        'virtual_tour_url',
        'nearby_places',
        'verified_at',
    ];

    protected $casts = [
        'price' => 'decimal:2',
        'size' => 'decimal:8',
        'house_age' => 'integer',
        'latitude' => 'decimal:7',
        'longitude' => 'decimal:7',
        'amenities' => 'array',
        'metadata' => 'array',
        'nearby_places' => 'array',
        'published_at' => 'datetime',
        'approved_at' => 'datetime',
        'verified_at' => 'datetime',
        'available_from' => 'datetime',
        'status' => PropertyStatus::class,
        'is_available' => 'boolean',
    ];

    protected static function booted(): void
    {
        static::creating(function (Property $property): void {
            $property->public_id ??= (string) Str::uuid();
            $property->slug ??= Str::slug(Str::limit($property->title, 60) . '-' . Str::random(6));
        });

        static::updating(function (Property $property) {
            if ($property->isDirty('price')) {
                PropertyPriceHistory::create([
                    'property_id' => $property->id,
                    'old_price' => $property->getOriginal('price'),
                    'new_price' => $property->price,
                    'changed_at' => now(),
                ]);
            }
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

    public function owner()
    {
        return $this->belongsTo(User::class, 'owner_id');
    }

    public function approver()
    {
        return $this->belongsTo(User::class, 'approved_by');
    }

    public function favoritedBy(): BelongsToMany
    {
        return $this->belongsToMany(User::class, 'property_favorites')
            ->using(PropertyFavoritePivot::class)
            ->withPivot(['public_id', 'owner_id', 'owner_read_at'])
            ->withTimestamps();
    }

    public function inquiries()
    {
        return $this->hasMany(PropertyInquiry::class);
    }

    public function auctions()
    {
        return $this->hasMany(Auction::class);
    }

    public function activeAuction()
    {
        return $this->hasOne(Auction::class)->where('status', 'active')->latest();
    }

    public function priceHistory()
    {
        return $this->hasMany(PropertyPriceHistory::class)->orderByDesc('changed_at');
    }

    public function rooms()
    {
        return $this->hasMany(Room::class);
    }

    public function shouldBeSearchable(): bool
    {
        return $this->resolveStatusEnum() === PropertyStatus::Approved;
    }

    public function toSearchableArray(): array
    {
        $status = $this->resolveStatusEnum();

        return [
            'id' => $this->id,
            'public_id' => $this->public_id,
            'title' => $this->title,
            'type' => $this->type,
            'category' => $this->category,
            'city' => $this->city,
            'state' => $this->state,
            'country' => $this->country,
            'price' => $this->price,
            'currency' => $this->currency,
            'status' => $status?->value ?? $this->status,
            'amenities' => $this->amenities,
            'description' => $this->description,
        ];
    }

    public function registerMediaCollections(): void
    {
        $this
            ->addMediaCollection('gallery')
            ->useFallbackUrl(asset('images/placeholders/property.jpg'))
            ->useDisk(config('photos.disk', 'public'));

        // Listing photos are optimized before storage; clients use the canonical
        // media URL, so unused responsive copies would consume extra disk space.
    }

    public function registerMediaConversions(?Media $media = null): void
    {
        if (! $this->canProcessImages()) {
            return;
        }

        // Conversions disabled to prevent synchronous processing timeouts
        // $this
        //     ->addMediaConversion('thumb')
        //     ->width(320)
        //     ->height(240)
        //     ->format('webp')
        //     ->performOnCollections('gallery');

        // Conversions disabled to prevent synchronous processing timeouts
        // $this
        //     ->addMediaConversion('preview')
        //     ->width(1280)
        //     ->height(720)
        //     ->format('webp')
        //     ->performOnCollections('gallery');
    }

    public function getRouteKeyName(): string
    {
        return 'public_id';
    }

    public function scopeApproved(Builder $query): Builder
    {
        return $query->where('status', PropertyStatus::Approved);
    }

    /**
     * Approved listings a subscriber may publish in one market: the organization's
     * listings, or the user's personal ones when no organization is given.
     */
    public function scopeSubscribableInMarket(Builder $query, object $market, ?PropertyOrganization $organization, int $userId): Builder
    {
        return $query
            ->when($organization,
                fn ($q) => $q->where('property_organization_id', $organization->id),
                fn ($q) => $q->where('owner_id', $userId)->whereNull('property_organization_id'))
            ->approved()
            ->where(fn ($q) => $q->where('country', $market->code)->orWhere('country', $market->name));
    }

    private function resolveStatusEnum(): ?PropertyStatus
    {
        if ($this->status instanceof PropertyStatus) {
            return $this->status;
        }

        if (is_string($this->status)) {
            return PropertyStatus::tryFrom($this->status);
        }

        return null;
    }

    private function canProcessImages(): bool
    {
        return extension_loaded('gd') || extension_loaded('imagick');
    }
}
