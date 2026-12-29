<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

/** Proof that an account was erased. status: files_pending, completed. */
class AccountDeletion extends Model
{
    use HasUuids;

    protected $fillable = ['user_id', 'channel', 'status', 'summary', 'completed_at'];

    protected $casts = ['summary' => 'array', 'completed_at' => 'datetime'];

    public function uniqueIds(): array
    {
        return ['public_id'];
    }

    public function files(): HasMany
    {
        return $this->hasMany(AccountDeletionFile::class);
    }
}
