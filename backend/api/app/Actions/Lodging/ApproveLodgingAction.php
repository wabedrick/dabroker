<?php

namespace App\Actions\Lodging;

use App\Actions\Moderation\RecordListingModerationAction;
use App\Models\Lodging;
use App\Models\User;
use App\Notifications\AccountNotification;
use App\Services\MarketplaceVerificationService;
use Illuminate\Support\Facades\DB;

/** Staff open a lodging for bookings once its verification allows it. */
class ApproveLodgingAction
{
    public function __construct(
        private readonly MarketplaceVerificationService $verification,
        private readonly RecordListingModerationAction $recordListingModerationAction,
    ) {}

    public function __invoke(User $moderator, Lodging $lodging): Lodging
    {
        $lodging = DB::transaction(function () use ($moderator, $lodging): Lodging {
            $lodging = Lodging::query()->lockForUpdate()->findOrFail($lodging->id);
            $this->verification->assertCanPublish($lodging);

            $previousStatus = $lodging->status;
            $lodging->forceFill([
                'status' => 'approved',
                'approved_at' => now(),
                'approved_by' => $moderator->id,
                'rejection_reason' => null,
                'published_at' => $lodging->published_at ?? now(),
            ])->save();
            ($this->recordListingModerationAction)($moderator, $lodging, 'lodging_approved', $previousStatus, 'approved');

            return $lodging;
        }, 3);

        AccountNotification::send($lodging->host, new AccountNotification(
            'listing.approved', 'Lodging approved', "Your lodging \"{$lodging->title}\" is approved and open for bookings.",
            AccountNotification::target('lodging', $lodging->public_id),
        ));

        return $lodging;
    }
}
