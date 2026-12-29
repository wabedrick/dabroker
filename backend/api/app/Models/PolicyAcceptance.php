<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

/** When an account agreed to one version of the Terms and Community Guidelines. */
class PolicyAcceptance extends Model
{
    protected $fillable = ['user_id', 'version', 'accepted_at'];

    protected $casts = ['accepted_at' => 'datetime'];
}
