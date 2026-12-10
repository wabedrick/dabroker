<?php

namespace App\Services;

use App\Enums\PropertyStatus;
use App\Models\ModerationLog;
use App\Models\Property;
use App\Models\User;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class PropertyPublication
{
    public function __construct(private readonly MarketplaceVerificationService $verification, private readonly OwnerListingLimit $limits) {}

    public function approvePending(Property $property, bool $deferLimit = false): bool
    {
        return DB::transaction(function () use ($property, $deferLimit): bool {
            // Serialize automatic publications and verification decisions for this owner.
            $property = Property::whereKey($property->id)->lockForUpdate()->firstOrFail();
            $owner = User::whereKey($property->owner_id)->lockForUpdate()->firstOrFail();
            if ($property->status !== PropertyStatus::Pending || ! $owner->can('properties.create') || ! ($case = $this->verification->propertyOwnerApproval($owner))) {
                return false;
            }
            try {
                $this->verification->assertCanPublish($property);
            } catch (ValidationException) {
                return false; // Organization authorization may still be outstanding.
            }
            try {
                $this->limits->assertCanPublish($property);
            } catch (ValidationException $error) {
                if ($deferLimit) {
                    return false;
                }
                throw $error;
            }
            $property->forceFill([
                'status' => PropertyStatus::Approved, 'approved_at' => now(),
                'approved_by' => null, 'rejection_reason' => null,
                'published_at' => $property->published_at ?? now(),
            ])->save();
            // Automatic approval is not a property inspection or an ownership review.
            $this->audit($property, 'property_auto_approved', 'pending', 'approved', null,
                ['owner_verification_id' => $case->public_id]);

            return true;
        }, 3);
    }

    public function ownerDecision(User $owner, int $reviewer): void
    {
        DB::transaction(function () use ($owner, $reviewer): void {
            // Match the existing publication lock order: properties, then owner.
            $properties = Property::where('owner_id', $owner->id)
                ->whereIn('status', [PropertyStatus::Pending, PropertyStatus::Approved])->orderBy('id')->lockForUpdate()->get();
            $owner = User::whereKey($owner->id)->lockForUpdate()->firstOrFail();
            if ($this->verification->propertyOwnerApproval($owner)) {
                foreach ($properties->where('status', PropertyStatus::Pending) as $property) {
                    $this->approvePending($property, deferLimit: true);
                }

                return;
            }
            // Suspension withdraws publications without deleting properties or optional evidence.
            foreach ($properties->where('status', PropertyStatus::Approved) as $property) {
                $property->forceFill(['status' => PropertyStatus::Pending, 'approved_at' => null, 'approved_by' => null])->save();
                $this->audit($property, 'property_owner_verification_suspended', 'approved', 'pending', $reviewer);
            }
        }, 3);
    }

    private function audit(Property $property, string $action, string $from, string $to, ?int $actor, array $meta = []): void
    {
        ModerationLog::create([
            'moderatable_type' => Property::class, 'moderatable_id' => $property->id,
            'moderatable_public_id' => $property->public_id, 'performed_by' => $actor,
            'action' => $action, 'previous_status' => $from, 'new_status' => $to,
            'old_values' => ['status' => $from], 'new_values' => ['status' => $to], 'meta' => $meta,
        ]);
    }
}
