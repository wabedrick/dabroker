<?php

namespace App\Http\Controllers\API;

use App\Notifications\AccountNotification;
use App\Enums\PropertyStatus;
use App\Http\Controllers\Controller;
use App\Http\Requests\Property\RejectPropertyRequest;
use App\Http\Resources\PropertyResource;
use App\Models\ModerationLog;
use App\Models\Property;
use Illuminate\Support\Facades\Auth;
use App\Services\MarketplaceVerificationService;
use App\Services\OwnerListingLimit;
use Illuminate\Support\Facades\DB;

class PropertyApprovalController extends Controller
{
    public function approve(Property $property, MarketplaceVerificationService $verification, OwnerListingLimit $listingLimit): PropertyResource
    {
        $this->authorize('approve', Property::class);

        $property = DB::transaction(function () use ($property, $verification, $listingLimit): Property {
            $property = Property::query()->lockForUpdate()->findOrFail($property->id);
            $listingLimit->assertCanPublish($property, $property->status === PropertyStatus::Approved);
            $ownership = $verification->assertCanPublish($property);

            $previousStatus = $property->status;

            $property->forceFill([
                'status' => PropertyStatus::Approved,
                'approved_at' => now(),
                'verified_at' => $ownership?->reviewed_at ?? $property->verified_at,
                'approved_by' => Auth::id(),
                'rejection_reason' => null,
                'published_at' => $property->published_at ?? now(),
            ])->save();

            $this->logModeration(
                $property,
                'property_approved',
                null,
                ['status' => $previousStatus?->value],
                ['status' => PropertyStatus::Approved->value],
            );

            return $property;
        }, 3);

        AccountNotification::send($property->owner, new AccountNotification(
            'listing.approved', 'Listing approved', "Your property \"{$property->title}\" is approved and visible to buyers.",
            AccountNotification::target('property', $property->public_id),
        ));

        return new PropertyResource($property->fresh(['owner', 'approver']));
    }

    public function reject(RejectPropertyRequest $request, Property $property): PropertyResource
    {
        $this->authorize('approve', Property::class);

        $previousStatus = $property->status;

        $property->forceFill([
            'status' => PropertyStatus::Rejected,
            'approved_at' => null,
            'approved_by' => Auth::id(),
            'rejection_reason' => $request->validated()['reason'],
        ])->save();

        $this->logModeration(
            $property,
            'property_rejected',
            $request->validated()['reason'],
            ['status' => $previousStatus?->value],
            ['status' => PropertyStatus::Rejected->value],
        );

        AccountNotification::send($property->owner, new AccountNotification(
            'listing.rejected', 'Listing not approved',
            "Your property \"{$property->title}\" was not approved: {$request->validated()['reason']}",
            AccountNotification::target('property', $property->public_id),
        ));

        return new PropertyResource($property->fresh(['owner', 'approver']));
    }

    private function logModeration(
        Property $property,
        string $action,
        ?string $reason,
        array $oldValues,
        array $newValues
    ): void {
        ModerationLog::create([
            'moderatable_type' => Property::class,
            'moderatable_id' => $property->id,
            'moderatable_public_id' => $property->public_id,
            'performed_by' => Auth::id(),
            'action' => $action,
            'previous_status' => $oldValues['status'] ?? null,
            'new_status' => $newValues['status'] ?? null,
            'reason' => $reason,
            'old_values' => $oldValues,
            'new_values' => $newValues,
        ]);
    }
}
