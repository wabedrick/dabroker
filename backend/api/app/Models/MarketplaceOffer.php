<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class MarketplaceOffer extends Model
{
    protected $fillable = ['country_code', 'code', 'kind', 'name', 'description', 'price_minor', 'annual_price_minor', 'terms', 'active'];

    protected $casts = ['price_minor' => 'integer', 'annual_price_minor' => 'integer', 'terms' => 'array', 'active' => 'boolean'];

    protected $hidden = ['id', 'created_at', 'updated_at'];
}
