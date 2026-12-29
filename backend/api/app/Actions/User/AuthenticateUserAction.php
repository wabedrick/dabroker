<?php

namespace App\Actions\User;

use App\Models\User;
use App\Services\SecurityMonitor;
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

    public function __construct(
        private readonly GetVerificationEmailAction $getVerificationEmailAction,
        private readonly ConfirmAdministratorSignInAction $confirmAdministratorSignInAction,
        private readonly SecurityMonitor $securityMonitor,
    ) {}

    public function __invoke(string $identifier, string $password, ?string $code = null, ?string $trustedDevice = null): User
    {
        $user = User::query()->identifiedBy($identifier)->first();
        // Count by account as well as by what was typed: an account's email, phone and
        // any spelling the database treats as equal all reach the same account.
        $limiterKeys = ['login:'.hash('sha256', mb_strtolower(trim($identifier)))];
        if ($user) {
            $limiterKeys[] = 'login:account:'.$user->id;
        }
        foreach ($limiterKeys as $limiterKey) {
            if (RateLimiter::tooManyAttempts($limiterKey, self::MAX_FAILURES)) {
                throw ValidationException::withMessages([
                    'identifier' => [__('auth.throttle', ['seconds' => RateLimiter::availableIn($limiterKey)])],
                ])->status(429);
            }
        }

        // Hash even when the account doesn't exist, so response time doesn't reveal which accounts exist.
        $passwordMatches = Hash::check($password, $user?->password ?? self::dummyHash());
        if (! $user || ! $passwordMatches) {
            $failures = max(array_map(fn (string $key) => RateLimiter::hit($key, self::LOCK_SECONDS), $limiterKeys));
            $this->recordFailure($identifier, $user, $failures);
            throw ValidationException::withMessages(['identifier' => [__('auth.failed')]]);
        }
        array_map(RateLimiter::clear(...), $limiterKeys);

        $this->guardStatus($user);
        ($this->confirmAdministratorSignInAction)($user, $code, $trustedDevice);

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

    /**
     * The sign-in name is not logged (people sometimes type their password
     * there); a keyed fingerprint still shows one account being targeted from
     * many addresses.
     */
    private function recordFailure(string $identifier, ?User $user, int $failures): void
    {
        $context = [
            'account_id' => $user?->id,
            'known_account' => $user !== null,
            'identifier_fingerprint' => substr(hash_hmac('sha256', mb_strtolower(trim($identifier)), (string) config('app.key')), 0, 16),
            'failures' => $failures,
        ];
        $this->securityMonitor->record('auth.login_failed', $context);
        if ($failures === self::MAX_FAILURES) {
            $this->securityMonitor->record('auth.account_locked', $context + ['locked_seconds' => self::LOCK_SECONDS]);
        }
    }

    private static function dummyHash(): string
    {
        static $hash = null;

        return $hash ??= Hash::make('dabroker-timing-placeholder');
    }
}
