<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Support\Carbon;

class MarketplaceVerification extends Model
{
    use HasUuids;

    protected $attributes = ['status' => 'pending'];

    protected $casts = ['reviewed_at' => 'datetime', 'inspected_on' => 'date'];

    protected $guarded = ['id', 'public_id'];

    public static function evidenceRetentionCutoff(): Carbon
    {
        return now()->subDays(max(1, (int) config('marketplace.retention_days')));
    }

    public function evidenceRetained(): bool
    {
        return $this->created_at->greaterThan(self::evidenceRetentionCutoff());
    }

    /** The kind of evidence, as written in messages to people. */
    public function kindLabel(): string
    {
        return $this->kind === 'authorization' ? 'staff authorization' : $this->kind;
    }

    public function uniqueIds(): array
    {
        return ['public_id'];
    }

    public function property()
    {
        return $this->belongsTo(Property::class);
    }

    public function applicant()
    {
        return $this->belongsTo(User::class, 'submitted_by');
    }

    public function lodging()
    {
        return $this->belongsTo(Lodging::class);
    }

    public function evidence()
    {
        return $this->hasMany(MarketplaceEvidence::class, 'verification_id');
    }
}
