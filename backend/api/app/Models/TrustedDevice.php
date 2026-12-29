<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

/** A device an administrator chose to trust. Only a hash of its token is kept. */
class TrustedDevice extends Model
{
    protected $fillable = ['user_id', 'token_hash', 'expires_at', 'last_used_at'];

    protected $hidden = ['token_hash'];

    protected $casts = ['expires_at' => 'datetime', 'last_used_at' => 'datetime'];
}
