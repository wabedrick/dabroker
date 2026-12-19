<?php

namespace App\Actions\User;

use App\Models\User;
use Illuminate\Validation\ValidationException;

/** The address account codes go to; an account without one cannot be verified. */
class GetVerificationEmailAction
{
    public function __invoke(User $user): string
    {
        if (! $user->email) {
            throw ValidationException::withMessages([
                'identifier' => 'This account has no email address. Please contact support to add one before verification.',
            ]);
        }

        return $user->email;
    }
}
