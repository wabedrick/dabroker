<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;

/**
 * A staff record. It starts as an invitation (accepted_at null) and gives
 * access only once the invited account accepts. Revoking or declining sets
 * revoked_at.
 */
class PropertyOrganizationMember extends Model
{
    protected $fillable = ['user_id', 'accepted_at', 'revoked_at'];

    protected $casts = ['accepted_at' => 'datetime', 'revoked_at' => 'datetime'];

    public function organization()
    {
        return $this->belongsTo(PropertyOrganization::class, 'property_organization_id');
    }

    public function latestAuthorization()
    {
        return $this->hasOne(MarketplaceVerification::class, 'member_id')
            ->ofMany(['id' => 'max'], fn ($q) => $q->where('kind', 'authorization'));
    }

    /** Accepted and not revoked: the only records that grant access. */
    public function scopeActive(Builder $query): Builder
    {
        return $query->whereNull('revoked_at')->whereNotNull('accepted_at');
    }

    /** Invited, not yet accepted, declined or withdrawn. */
    public function scopePending(Builder $query): Builder
    {
        return $query->whereNull('revoked_at')->whereNull('accepted_at');
    }
}
