<?php

namespace App\Actions\Lodging;

use App\Actions\Moderation\FlagReviewedListingEditAction;
use App\Models\Lodging;
use App\Models\User;
use App\Notifications\AccountNotification;
use App\Services\MarketplaceVerificationService;
use Illuminate\Support\Facades\DB;

/**
 * A host edits their lodging. Moving a published lodging hides it until staff
 * approve it again; reopening one checks it may still be published. Staff hear
 * about other notable edits to a lodging they approved.
 */
class UpdateLodgingAction
{
    private const LOCATION_FIELDS = ['country', 'city', 'address', 'latitude', 'longitude'];

    public function __construct(
        private readonly MarketplaceVerificationService $verification,
        private readonly FlagReviewedListingEditAction $flagReviewedListingEdit,
    ) {}

    /** @param  array<string, mixed>  $changes  validated lodging fields */
    public function __invoke(User $host, Lodging $lodging, array $changes): void
    {
        abort_if($lodging->host_id !== $host->id, 403, 'Unauthorized');

        DB::transaction(function () use ($host, $lodging, $changes): void {
            $current = Lodging::query()->lockForUpdate()->findOrFail($lodging->id);
            $current->fill($changes);
            if ($current->status === 'approved' && $current->isDirty(self::LOCATION_FIELDS)
                && $this->verification->requiresVerification($current)) {
                $current->forceFill(['status' => 'pending', 'approved_at' => null, 'approved_by' => null]);
                AccountNotification::staff(new AccountNotification(
                    'listing.resubmitted', 'Lodging needs re-approval',
                    $host->name." changed the location of \"{$current->title}\". It is hidden until it is approved again.",
                    AccountNotification::target('lodging_review', $current->public_id),
                ), exceptUserId: (int) $host->id);
            }
            if ($current->status === 'approved' && $current->is_available && $current->isDirty('is_available')) {
                $this->verification->assertCanPublish($current);
            }
            $this->flagReviewedListingEdit->forChanges($current, $host);
            $current->save();
        }, 3);
    }
}
