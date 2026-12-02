<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class PropertyOrganizationMember extends Model
{
    protected $fillable = ['user_id', 'revoked_at'];

    protected $casts = ['revoked_at' => 'datetime'];
}
