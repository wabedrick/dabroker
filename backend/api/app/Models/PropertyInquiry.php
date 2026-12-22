<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Str;

class PropertyInquiry extends Model
{
    use HasFactory;

    public const STATUS_OPEN = 'open';
    public const STATUS_RESPONDED = 'responded';
    public const STATUS_CLOSED = 'closed';

    protected $fillable = [
        'public_id',
        'property_id',
        'booking_id',
        'owner_id',
        'sender_id',
        'contact_method',
        'contact_value',
        'status',
        'responded_at',
        'read_at',
        'buyer_read_at',
        'metadata',
        'message',
    ];

    protected $casts = [
        'metadata' => 'array',
        'responded_at' => 'datetime',
        'read_at' => 'datetime',
        'buyer_read_at' => 'datetime',
    ];

    public function getRouteKeyName(): string
    {
        return 'public_id';
    }

    public function scopeVisibleInInbox(Builder $query): Builder
    {
        // Email and phone enquiries can store their only message on the enquiry itself.
        return $query->where(fn (Builder $threads) => $threads
            ->whereIn('contact_method', ['email', 'phone'])
            ->orWhereHas('messages'));
    }

    public function scopeManagedBy(Builder $query, int $userId): Builder
    {
        $listingAccess = fn ($listing) => $listing->withTrashed()->where(function ($listing) use ($userId) {
            $listing->whereNull('property_organization_id')->orWhereIn('property_organization_id',
                PropertyOrganization::authorizedFor($userId)->select('id'));
        });
        return $query->where('owner_id', $userId)->where(fn ($subjects) => $subjects
            ->whereHas('property', $listingAccess)->orWhereHas('booking.lodging', $listingAccess));
    }

    public function managerHasAccess(): bool
    {
        return self::whereKey($this->id)->managedBy($this->owner_id)->exists();
    }

    protected static function booted(): void
    {
        static::creating(function (PropertyInquiry $inquiry): void {
            $inquiry->public_id ??= (string) Str::uuid();
        });
    }

    public function conversationTitle(): string
    {
        return $this->property?->title ?: ($this->booking?->lodging?->title ?: ($this->booking_id ? 'Booking' : 'Enquiry'));
    }

    public function property()
    {
        return $this->belongsTo(Property::class);
    }

    public function booking()
    {
        return $this->belongsTo(Booking::class);
    }

    public function owner()
    {
        return $this->belongsTo(User::class, 'owner_id');
    }

    public function sender()
    {
        return $this->belongsTo(User::class, 'sender_id');
    }

    public function messages()
    {
        return $this->hasMany(PropertyInquiryMessage::class, 'property_inquiry_id')
            ->with('sender:id,name,preferred_role')
            ->orderBy('created_at');
    }
}
