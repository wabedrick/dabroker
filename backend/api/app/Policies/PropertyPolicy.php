<?php

namespace App\Policies;

use App\Enums\PropertyStatus;
use App\Models\Property;
use App\Models\User;

class PropertyPolicy
{
    public function view(User $user, Property $property): bool
    {
        return $property->owner_id === $user->id || $this->canModerate($user);
    }

    public function update(User $user, Property $property): bool
    {
        if ($this->canModerate($user)) {
            return true;
        }

        if ($property->status === PropertyStatus::Approved) {
            return $property->owner_id === $user->id
                && app(\App\Services\MarketplaceVerificationService::class)->propertyOwnerApproval($user) !== null;
        }

        return $property->owner_id === $user->id;
    }

    public function delete(User $user, Property $property): bool
    {
        // Staff deleting someone else's listing must use the super-admin approval queue.
        return $property->owner_id === $user->id;
    }

    public function updateAvailability(User $user, Property $property): bool
    {
        return $property->owner_id === $user->id || $this->canModerate($user);
    }

    public function create(User $user): bool
    {
        return $user->can('properties.create');
    }

    public function approve(User $user): bool
    {
        return $this->canModerate($user);
    }

    private function canModerate(User $user): bool
    {
        return $user->hasAnyRole(['admin', 'super_admin']) && $user->can('properties.approve');
    }
}
