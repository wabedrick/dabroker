<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;

class ModerationDeletionRequest extends Model
{
    use HasUuids;

    protected $guarded = ['id', 'public_id'];

    protected $hidden = ['id', 'target_id', 'pending_key'];

    protected $casts = ['reviewed_at' => 'datetime'];

    public function uniqueIds(): array
    {
        return ['public_id'];
    }

    public function requester()
    {
        return $this->belongsTo(User::class, 'requested_by')->withTrashed();
    }

    public function reviewer()
    {
        return $this->belongsTo(User::class, 'reviewed_by')->withTrashed();
    }
}
