<?php

namespace App\Actions\User;

use App\Models\User;

/** Checks an account code; a registration code also activates the account. */
class VerifyAccountCodeAction
{
    public function __construct(private readonly CheckAccountCodeAction $checkAccountCodeAction) {}

    public function __invoke(User $user, string $purpose, string $code): User
    {
        ($this->checkAccountCodeAction)($user, $purpose, $code);

        if ($purpose === 'registration' && in_array($user->status, ['pending', 'active'], true)) {
            $user->update(['status' => 'active', 'email_verified_at' => now()]);
        }

        return $user;
    }
}
