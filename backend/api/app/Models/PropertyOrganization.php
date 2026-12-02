<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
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
}
