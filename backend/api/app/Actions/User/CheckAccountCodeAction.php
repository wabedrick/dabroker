<?php

namespace App\Actions\User;

use App\Models\User;
use App\Services\OtpService;
use Illuminate\Validation\ValidationException;

/** Throws unless the one-time code is valid for this account and purpose. */
class CheckAccountCodeAction
{
    public function __construct(
        private readonly OtpService $otp,
        private readonly GetVerificationEmailAction $getVerificationEmailAction,
    ) {}

    public function __invoke(User $user, string $purpose, string $code): void
    {
        if (! $this->otp->verify(($this->getVerificationEmailAction)($user), $purpose, $code)) {
            throw ValidationException::withMessages(['otp' => __('Invalid or expired OTP code.')]);
        }
    }
}
