<?php

namespace App\Actions\User;

use App\Models\User;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Validation\ValidationException;

/**
 * Checks a sign-in and returns the account. The route limit is per address;
 * this one is per account, so password guessing spread over many addresses
 * is still capped.
 */
class AuthenticateUserAction
{
    /** Failed sign-ins allowed per account in LOCK_SECONDS, from any address. */
    private const MAX_FAILURES = 10;

    private const LOCK_SECONDS = 900;

    public function __construct(private readonly GetVerificationEmailAction $getVerificationEmailAction) {}

    public function __invoke(string $identifier, string $password): User
    {
        $limiterKey = 'login:'.hash('sha256', mb_strtolower(trim($identifier)));
        if (RateLimiter::tooManyAttempts($limiterKey, self::MAX_FAILURES)) {
            throw ValidationException::withMessages([
                'identifier' => [__('auth.throttle', ['seconds' => RateLimiter::availableIn($limiterKey)])],
            ])->status(429);
        }

        $user = User::query()->identifiedBy($identifier)->first();
        // Hash even when the account doesn't exist, so response time doesn't reveal which accounts exist.
        $passwordMatches = Hash::check($password, $user?->password ?? self::dummyHash());
        if (! $user || ! $passwordMatches) {
            RateLimiter::hit($limiterKey, self::LOCK_SECONDS);
            throw ValidationException::withMessages(['identifier' => [__('auth.failed')]]);
        }
        RateLimiter::clear($limiterKey);

        $this->guardStatus($user);

        return $user;
    }

    private function guardStatus(User $user): void
    {
        if ($user->status === 'pending' || ($user->status === 'active' && ! $user->email_verified_at)) {
            // Sign-in must not wait for email or replace a code the person already has;
            // the verification screen asks for new codes through the rate-limited resend endpoint.
            ($this->getVerificationEmailAction)($user);
            throw ValidationException::withMessages(['identifier' => 'OTP_VERIFICATION_REQUIRED']);
        }
        if ($user->status !== 'active') {
            throw ValidationException::withMessages(['identifier' => [__('auth.failed')]]);
        }
    }

    private static function dummyHash(): string
    {
        static $hash = null;

        return $hash ??= Hash::make('dabroker-timing-placeholder');
    }
}
