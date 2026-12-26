<?php

namespace App\Services;

use App\Services\OtpChannels\EmailOtpChannel;
use Illuminate\Http\Exceptions\ThrottleRequestsException;
use Illuminate\Contracts\Cache\LockTimeoutException;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\RateLimiter;
use InvalidArgumentException;

/**
 * Emails and checks one-time codes. Each code allows a few guesses, and each
 * address has its own limits on codes sent and wrong guesses, so asking for a
 * new code or changing network never buys an attacker unlimited guesses.
 */
class OtpService
{
    private const CACHE_PREFIX = 'otp:';

    private const SEND_WINDOW_SECONDS = 3600;

    private const FAILURE_WINDOW_SECONDS = 86400;

    public function __construct(private readonly EmailOtpChannel $emailChannel) {}

    public function send(string $identifier, string $purpose): string
    {
        if (! filter_var($identifier, FILTER_VALIDATE_EMAIL)) {
            throw new InvalidArgumentException('Verification codes can only be delivered to email addresses.');
        }

        $code = (string) random_int(100000, 999999);
        $key = $this->cacheKey($identifier, $purpose);
        $ttl = config('otp.ttl', 300);

        $payload = [
            'digest' => $this->digest($key, $code),
            'attempts' => 0,
            'expires_at' => now()->addSeconds($ttl)->timestamp,
        ];

        // Counted before sending, so parallel requests cannot slip past the limit.
        $this->refuseIfOver($key.':sends', (int) config('otp.max_sends_per_hour', 5));
        RateLimiter::hit($key.':sends', self::SEND_WINDOW_SECONDS);
        try {
            $this->emailChannel->send($identifier, $code, $purpose);
        } catch (\Throwable $error) {
            RateLimiter::decrement($key.':sends', self::SEND_WINDOW_SECONDS);
            throw $error;
        }
        Cache::lock($key.':lock', 5)->block(2, fn () => Cache::put($key, $payload, $ttl));

        return $code;
    }

    public function verify(string $identifier, string $purpose, string $code): bool
    {
        $key = $this->cacheKey($identifier, $purpose);
        $this->refuseIfOver($key.':failures', (int) config('otp.max_failures_per_day', 20));
        try {
            return Cache::lock($key.':lock', 5)->block(2, fn () => $this->consume($key, $code));
        } catch (LockTimeoutException) {
            return false;
        }
    }

    private function refuseIfOver(string $limiterKey, int $limit): void
    {
        if (RateLimiter::tooManyAttempts($limiterKey, $limit)) {
            throw new ThrottleRequestsException('Too many verification code requests. Please try again later.',
                headers: ['Retry-After' => RateLimiter::availableIn($limiterKey)]);
        }
    }

    private function digest(string $key, string $code): string
    {
        return hash_hmac('sha256', $key.'|'.$code, (string) config('app.key'));
    }

    private function consume(string $key, string $code): bool
    {
        $payload = Cache::get($key);
        if (! isset($payload['digest']) || $payload['expires_at'] <= now()->timestamp) {
            return false;
        }

        $maxAttempts = config('otp.max_attempts', 5);
        $attempts = $payload['attempts'] ?? 0;

        if ($attempts >= $maxAttempts) {
            Cache::forget($key);

            return false;
        }

        $isValid = hash_equals($payload['digest'], $this->digest($key, $code));

        if ($isValid) {
            Cache::forget($key);
            RateLimiter::clear($key.':failures');

            return true;
        }

        RateLimiter::hit($key.':failures', self::FAILURE_WINDOW_SECONDS);
        $payload['attempts'] = $attempts + 1;
        $remainingSeconds = max(($payload['expires_at'] ?? now()->timestamp) - now()->timestamp, 0);

        if ($remainingSeconds <= 0) {
            Cache::forget($key);

            return false;
        }

        Cache::put($key, $payload, $remainingSeconds);

        return false;
    }

    private function cacheKey(string $identifier, string $purpose): string
    {
        return sprintf('%s%s:%s', self::CACHE_PREFIX, $purpose, sha1($identifier));
    }
}
