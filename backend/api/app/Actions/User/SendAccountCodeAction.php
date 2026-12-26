<?php

namespace App\Actions\User;

use App\Models\User;
use App\Services\OtpService;
use Illuminate\Http\Exceptions\ThrottleRequestsException;
use Illuminate\Support\Facades\Log;

/** Emails a one-time code for registration, sign-in or a password reset. */
class SendAccountCodeAction
{
    public function __construct(
        private readonly OtpService $otp,
        private readonly GetVerificationEmailAction $getVerificationEmailAction,
    ) {}

    /** @return bool whether the code was sent; a delivery failure is logged, not thrown */
    public function __invoke(User $user, string $purpose): bool
    {
        $email = ($this->getVerificationEmailAction)($user);
        try {
            $this->otp->send($email, $purpose);
        } catch (ThrottleRequestsException $error) {
            throw $error;
        } catch (\Throwable $error) {
            Log::error('Failed to send account code', ['purpose' => $purpose, 'error_type' => $error::class]);

            return false;
        }

        return true;
    }
}
