<?php

namespace App\Actions\User;

use App\Models\User;
use Illuminate\Support\Facades\DB;

/** Saves profile changes under a row lock, so two edits cannot interleave. */
class UpdateProfileAction
{
    /** @param  array<string, mixed>  $changes  validated by UpdateProfileRequest */
    public function __invoke(User $user, array $changes): User
    {
        return DB::transaction(function () use ($user, $changes): User {
            $locked = User::whereKey($user->id)->lockForUpdate()->firstOrFail();
            $locked->update($changes);

            return $locked;
        });
    }
}
