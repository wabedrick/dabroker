<?php

namespace App\Actions\User;

use App\Models\User;
use App\Services\SecurityMonitor;
use App\Services\TrustedDevices;
use Illuminate\Validation\ValidationException;

/**
 * The second sign-in step for administrators. Once the password is right, they
 * must also enter a code emailed to them, unless this is a device they trusted
 * after entering one. Everyone else passes straight through.
 *
 * The code has its own purpose, which the public code endpoints do not accept,
 * so only someone who knows the password can request or use up these codes.
 */
class ConfirmAdministratorSignInAction
{
    public const PURPOSE = 'admin_login';

    /** Tells the apps to ask for the code and sign in again with it. */
    public const CODE_REQUIRED = 'LOGIN_CODE_REQUIRED';

    public function __construct(
        private readonly SendAccountCodeAction $sendAccountCodeAction,
        private readonly CheckAccountCodeAction $checkAccountCodeAction,
        private readonly SecurityMonitor $securityMonitor,
        private readonly TrustedDevices $trustedDevices,
    ) {}

    /** Whether this account needs a code, so a sign-in with one proves the code was right. */
    public function appliesTo(User $user): bool
    {
        return config('otp.admin_login_code') && $user->hasAnyRole(['admin', 'super_admin']);
    }

    public function __invoke(User $user, ?string $code, ?string $trustedDevice = null): void
    {
        if (! $this->appliesTo($user)) {
            return;
        }
        if ($code === null) {
            if ($this->trustedDevices->recognises($user, $trustedDevice)) {
                return;
            }
            abort_unless(($this->sendAccountCodeAction)($user, self::PURPOSE), 503,
                'Could not send your sign-in code. Please try again later.');
            throw ValidationException::withMessages(['otp' => self::CODE_REQUIRED]);
        }
        try {
            ($this->checkAccountCodeAction)($user, self::PURPOSE, $code);
        } catch (ValidationException $error) {
            // Worth watching: whoever this is already has the password.
            $this->securityMonitor->record('admin.sign_in_code_rejected', ['account_id' => $user->id]);
            throw $error;
        }
    }
}
