<?php

namespace App\Actions\Moderation;

use App\Models\Property;
use App\Models\User;
use App\Notifications\AccountNotification;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

/**
 * Files a report about a live listing and alerts staff. Each person can hold
 * one report per listing; returns false when theirs already exists.
 */
final class ReportPropertyAction
{
    /** @param  array{reason: string, details?: ?string}  $data */
    public function __invoke(User $reporter, Property $property, array $data): bool
    {
        $saved = (bool) DB::table('property_reports')->insertOrIgnore([
            ...$data, 'reported_by' => $reporter->id, 'property_id' => $property->id,
            'public_id' => (string) Str::uuid(), 'created_at' => now(), 'updated_at' => now(),
        ]);

        if ($saved) {
            AccountNotification::staff(new AccountNotification(
                'moderation.report', 'Listing reported',
                "\"{$property->title}\" was reported ({$data['reason']}).",
                AccountNotification::target('property', $property->public_id),
            ), exceptUserId: $reporter->id);
        }

        return $saved;
    }
}
