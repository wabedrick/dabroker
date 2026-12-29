<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/**
 * A complaint about something a person posted. The table began with property
 * reports only, which is why it has that name.
 *
 * status: pending, under_review, resolved, dismissed.
 */
class ContentReport extends Model
{
    use HasUuids;

    public const SUBJECTS = ['property', 'lodging', 'photo', 'user', 'message', 'review'];

    public const REASONS = ['fraud', 'misleading', 'inappropriate', 'spam', 'duplicate', 'harassment', 'other'];

    public const CLOSED = ['resolved', 'dismissed'];

    protected $table = 'property_reports';

    protected $fillable = [
        'property_id', 'reported_by', 'reason', 'details', 'status', 'subject_type', 'subject_id',
        'subject_user_id', 'snapshot', 'reviewed_by', 'resolution', 'action_taken', 'reviewed_at',
    ];

    protected $casts = ['snapshot' => 'array', 'reviewed_at' => 'datetime'];

    public function uniqueIds(): array
    {
        return ['public_id'];
    }

    public function reporter(): BelongsTo
    {
        return $this->belongsTo(User::class, 'reported_by')->withTrashed();
    }

    public function subjectUser(): BelongsTo
    {
        return $this->belongsTo(User::class, 'subject_user_id')->withTrashed();
    }

    public function reviewer(): BelongsTo
    {
        return $this->belongsTo(User::class, 'reviewed_by')->withTrashed();
    }
}
