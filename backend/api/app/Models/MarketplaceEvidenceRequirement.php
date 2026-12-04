<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class MarketplaceEvidenceRequirement extends Model
{
    protected $fillable = ['country_code', 'kind', 'listing_type', 'minimum_documents', 'instructions', 'accepted_evidence'];

    protected $casts = ['minimum_documents' => 'integer', 'accepted_evidence' => 'array'];
}
