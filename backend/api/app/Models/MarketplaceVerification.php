<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Concerns\HasUuids;

class MarketplaceVerification extends Model
{
    use HasUuids;

    protected $casts = ['reviewed_at' => 'datetime'];

    protected $guarded = ['id', 'public_id'];

    public function uniqueIds(): array
    {
        return ['public_id'];
    }

    public function property()
    {
        return $this->belongsTo(Property::class);
    }

    public function lodging()
    {
        return $this->belongsTo(Lodging::class);
    }

    public function evidence()
    {
        return $this->hasMany(MarketplaceEvidence::class, 'verification_id');
    }
}
