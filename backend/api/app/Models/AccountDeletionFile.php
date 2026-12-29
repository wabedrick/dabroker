<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

/** A stored file of an erased account that has not been removed yet. */
class AccountDeletionFile extends Model
{
    protected $fillable = ['account_deletion_id', 'disk', 'path', 'attempts', 'last_error'];
}
