<?php

namespace App\Models;

// use Illuminate\Contracts\Auth\MustVerifyEmail;
use App\Models\Pivots\PropertyFavoritePivot;
use App\Models\Traits\Rateable;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;
use Illuminate\Foundation\Auth\User as Authenticatable;
use Illuminate\Notifications\Notifiable;
use Laravel\Sanctum\HasApiTokens;
use Spatie\MediaLibrary\HasMedia;
use Spatie\MediaLibrary\InteractsWithMedia;
use Spatie\Permission\Traits\HasRoles;

class User extends Authenticatable implements HasMedia
{
    /** @use HasFactory<\Database\Factories\UserFactory> */
    use HasApiTokens, HasFactory, HasRoles, \Illuminate\Database\Eloquent\SoftDeletes, InteractsWithMedia, Notifiable, Rateable;

    /**
     * The attributes that are mass assignable.
     *
     * @var list<string>
     */
    protected $fillable = [
        'name',
        'email',
        'phone',
        'country_code',
        'password',
        'status',
        'device_token',
        'preferred_role',
        'bio',
        'metadata',
        'last_login_at',
        // Deprecated: historical SMS verification only; new verification uses email.
        'phone_verified_at',
        'email_verified_at',
    ];

    /**
     * The attributes that should be hidden for serialization.
     *
     * @var list<string>
     */
    protected $hidden = [
        'password',
        'remember_token',
        'marketplace_phone_proof',
        'marketplace_email_proof',
        'legacy_listing_manager',
        'device_token',
    ];

    /**
     * Get the attributes that should be cast.
     *
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            'email_verified_at' => 'datetime',
            'phone_verified_at' => 'datetime',
            'last_login_at' => 'datetime',
            'password' => 'hashed',
            'metadata' => 'array',
            'notification_preferences' => 'array',
        ];
    }

    protected static function booted(): void
    {
        static::updating(function (User $user): void {
            foreach (['phone', 'email'] as $channel) {
                if ($user->isDirty($channel)) {
                    $user->{$channel.'_verified_at'} = null;
                    $user->{'marketplace_'.$channel.'_proof'} = null;
                }
            }
        });
        static::updated(function (User $user): void {
            if ($user->wasChanged(['password', 'email', 'status'])) {
                $user->trustedDevices()->delete();
            }
        });
    }

    public function trustedDevices()
    {
        return $this->hasMany(TrustedDevice::class);
    }

    public function notificationPreferences(): array
    {
        return array_replace_recursive($this->defaultNotificationPreferences(), $this->notification_preferences ?? []);
    }

    public const LEGACY_BROKER_ROLES = ['broker', 'traditional_broker', 'agent'];

    /** Accounts signed in to with this email address or phone number. */
    public function scopeIdentifiedBy(Builder $query, string $identifier): Builder
    {
        return $query->where(fn ($accounts) => $accounts->where('email', $identifier)->orWhere('phone', $identifier));
    }

    public function scopeLegacyBrokers(Builder $query): Builder
    {
        return $query->where(fn ($accounts) => $accounts->whereIn('preferred_role', self::LEGACY_BROKER_ROLES)
            ->orWhereHas('roles', fn ($roles) => $roles->whereIn('name', self::LEGACY_BROKER_ROLES)));
    }

    public function hasLegacyListingRole(): bool
    {
        return in_array($this->preferred_role, self::LEGACY_BROKER_ROLES, true) || $this->hasAnyRole(self::LEGACY_BROKER_ROLES);
    }

    public function notificationPreference(string $key, mixed $default = null): mixed
    {
        return data_get($this->notificationPreferences(), $key, $default);
    }

    private function defaultNotificationPreferences(): array
    {
        return [
            'inquiries' => [
                'push' => true,
                'email' => true,
            ],
            'favorites' => [
                'push' => true,
                'email' => false,
            ],
        ];
    }

    public function properties()
    {
        return $this->hasMany(Property::class, 'owner_id');
    }

    public function lodgings()
    {
        return $this->hasMany(Lodging::class, 'host_id');
    }

    public function auctions()
    {
        return $this->hasMany(Auction::class, 'seller_id');
    }

    public function bids()
    {
        return $this->hasMany(Bid::class);
    }

    public function bookings()
    {
        return $this->hasMany(Booking::class, 'user_id');
    }

    public function latestOwnerIdentity()
    {
        return $this->hasOne(MarketplaceVerification::class, 'submitted_by')->ofMany(['id' => 'max'],
            fn ($q) => $q->where('kind', 'identity'));
    }

    public function favoriteProperties(): BelongsToMany
    {
        return $this->belongsToMany(Property::class, 'property_favorites')
            ->using(PropertyFavoritePivot::class)
            ->withPivot(['public_id', 'owner_id', 'owner_read_at'])
            ->withTimestamps();
    }

    public function hasFavorited(Property $property): bool
    {
        if ($this->relationLoaded('favoriteProperties')) {
            return $this->favoriteProperties->contains('id', $property->id);
        }

        return $this->favoriteProperties()
            ->where('properties.id', $property->id)
            ->exists();
    }

    public function receivedPropertyInquiries()
    {
        return $this->hasMany(PropertyInquiry::class, 'owner_id');
    }

    public function sentPropertyInquiries()
    {
        return $this->hasMany(PropertyInquiry::class, 'sender_id');
    }

    public function registerMediaCollections(): void
    {
        $this->addMediaCollection('avatar')
            ->singleFile()
            ->useDisk(config('photos.disk', 'public'));
    }
}
