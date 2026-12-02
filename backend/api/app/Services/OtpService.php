<?php

namespace App\Services;

use App\Contracts\OtpChannel;
use Illuminate\Contracts\Cache\LockTimeoutException;
use Illuminate\Support\Facades\Cache;

class OtpService
{
    private const CACHE_PREFIX = 'otp:';

    public function __construct(private readonly OtpChannel $defaultChannel) {}

    public function send(string $identifier, string $purpose): string
    {
        $code = (string) random_int(100000, 999999);
        $key = $this->cacheKey($identifier, $purpose);
        $ttl = config('otp.ttl', 300);

        $payload = [
            'digest' => $this->digest($key, $code),
            'attempts' => 0,
            'expires_at' => now()->addSeconds($ttl)->timestamp,
        ];

        $channel = $this->resolveChannel($identifier);
        $channel->send($identifier, $code, $purpose);
        Cache::lock($key.':lock', 5)->block(2, fn () => Cache::put($key, $payload, $ttl));

        return $code;
    }

    private function resolveChannel(string $identifier): OtpChannel
    {
        $driver = config('otp.driver');
        
        // If driver is explicitly 'log', use it for everything
        if ($driver === 'log') {
            return $this->defaultChannel;
        }

        // Route to email channel if it's an email address
        if (filter_var($identifier, FILTER_VALIDATE_EMAIL)) {
            $emailConfig = config('otp.channels.email', []);
            return app()->make(\App\Services\OtpChannels\EmailOtpChannel::class, ['config' => $emailConfig]);
        }

        // Otherwise fallback to default configured provider (e.g., Twilio)
        return $this->defaultChannel;
    }


    public function verify(string $identifier, string $purpose, string $code): bool
    {
        // Allow hardcoded OTP for development
        $hardcodedOtp = config('otp.hardcoded_code');
        if (! str_starts_with($purpose, 'marketplace_contact_') && app()->environment('local', 'testing')
            && $hardcodedOtp && hash_equals((string) $hardcodedOtp, $code)) {
            return true;
        }

        $key = $this->cacheKey($identifier, $purpose);
        try {
            return Cache::lock($key.':lock', 5)->block(2, fn () => $this->consume($key, $code));
        } catch (LockTimeoutException) {
            return false;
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

            return true;
        }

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
