<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Concerns\HasUuids;

class PropertyOrganization extends Model
{
    use HasUuids;

    protected $fillable = ['representative_id', 'legal_name'];

    public function uniqueIds(): array
    {
        return ['public_id'];
    }

    public function members()
    {
        return $this->hasMany(PropertyOrganizationMember::class);
    }

    public function latestReview()
    {
        return $this->hasOne(MarketplaceVerification::class, 'organization_id')
            ->ofMany(['id' => 'max'], fn ($q) => $q->where('kind', 'organization'));
    }

    /**
     * Organizations the user represents or belongs to. Members whose invitation
     * is still open count, so they cannot act as independent reviewers either.
     */
    public function scopeAffiliatedWith(Builder $query, int $userId): Builder
    {
        return $query->where(fn ($organizations) => $organizations->where('representative_id', $userId)
            ->orWhereHas('members', fn ($members) => $members->where('user_id', $userId)->whereNull('revoked_at')));
    }

    public function scopeAuthorizedFor(Builder $query, int $userId): Builder
    {
        $current = fn ($review) => $review->where('status', 'approved')
            ->where('reviewed_at', '>', now()->subDays((int) config('marketplace.valid_days', 365)));
        return $query->whereHas('latestReview', $current)->where(function ($managers) use ($userId, $current) {
            $managers->where('representative_id', $userId)->orWhereHas('members', fn ($members) =>
                $members->where('user_id', $userId)->active()->whereHas('latestAuthorization', $current));
        });
    }
}
