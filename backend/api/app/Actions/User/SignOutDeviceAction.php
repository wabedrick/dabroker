<?php

namespace App\Actions\User;

use App\Models\User;
use Laravel\Sanctum\PersonalAccessToken;

/** Revokes a device's token and stops pushes to that phone. */
class SignOutDeviceAction
{
    public function __invoke(User $user, PersonalAccessToken $token): void
    {
        $token->delete();
        $user->forceFill(['device_token' => null])->save();
    }
}
