<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class MarketplaceFeatureFlag extends Model
{
    protected $fillable = ['scope', 'feature', 'enabled'];

    protected $casts = ['enabled' => 'boolean'];
}
