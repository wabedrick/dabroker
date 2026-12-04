<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class PropertyOrganizationMember extends Model
{
    protected $fillable = ['user_id', 'revoked_at'];

    protected $casts = ['revoked_at' => 'datetime'];

    public function latestAuthorization()
    {
        return $this->hasOne(MarketplaceVerification::class, 'member_id')
            ->ofMany(['id' => 'max'], fn ($q) => $q->where('kind', 'authorization'));
    }
}
