<?php

namespace App\Services;

use App\Models\User;
use Closure;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Support\Facades\DB;

/** An optional client UUID reuses the existing, uniquely indexed public ID. */
class ListingCreation
{
    public function once(User $user, string $model, string $ownerColumn, ?string $key, Closure $create, ?int $organizationId = null): Model
    {
        if ($key === null) {
            return $create(null);
        }
        try {
            return DB::transaction(function () use ($user, $model, $ownerColumn, $key, $create, $organizationId) {
                User::whereKey($user->id)->lockForUpdate()->firstOrFail();
                $existing = $model::withTrashed()->where('public_id', $key)->first();
                if ($existing) {
                    abort_unless($existing->{$ownerColumn} === $user->id, 409, 'This request ID is already in use.');
                    abort_if($existing->trashed(), 409, 'This listing was deleted. Start a new listing.');
                    if ($existing->property_organization_id !== null) {
                        abort_unless($existing->propertyOrganization()->authorizedFor($user->id)->exists(), 403);
                    }
                    $savedOrganization = $existing->property_organization_id === null ? null : (int) $existing->property_organization_id;
                    if ($savedOrganization !== $organizationId) {
                        throw \Illuminate\Validation\ValidationException::withMessages([
                            'organization' => 'This request belongs to a saved listing account. Retry with its original account or start a new listing.',
                        ]);
                    }

                    return $existing;
                }

                return $create($key);
            }, 3);
        } catch (UniqueConstraintViolationException $error) {
            abort(409, 'This request ID is already in use.');
        }
    }
}
