<?php

namespace App\Actions\User;

use App\Models\User;

/**
 * Sets a new password after a valid reset code, activates a pending account
 * (the code proves the email) and signs out every device.
 */
class ResetPasswordAction
{
    public function __construct(private readonly CheckAccountCodeAction $checkAccountCodeAction) {}

    public function __invoke(User $user, string $code, string $password): void
    {
        ($this->checkAccountCodeAction)($user, 'password_reset', $code);

        $user->forceFill([
            'password' => $password,
            'status' => $user->status === 'pending' ? 'active' : $user->status,
            'email_verified_at' => $user->email_verified_at ?? now(),
        ])->save();
        $user->tokens()->delete();
    }
}
