<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Concerns\HasUuids;

class MarketplaceEvidence extends Model
{
    use HasUuids;

    protected $fillable = ['disk', 'path', 'content_type'];

    public function uniqueIds(): array
    {
        return ['public_id'];
    }
}
