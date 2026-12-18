<?php

namespace App\Services\Push;

use Google\Auth\Credentials\ServiceAccountCredentials;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use RuntimeException;

/**
 * Sends one push through Firebase Cloud Messaging (HTTP v1). The service
 * account key stays on the server, outside the repository; its path is
 * FIREBASE_CREDENTIALS. Access tokens come from Google's auth library and
 * are cached until shortly before they expire.
 */
class FirebasePushSender
{
    private const SCOPE = 'https://www.googleapis.com/auth/firebase.messaging';

    public static function configured(): bool
    {
        $path = (string) config('services.firebase.credentials');

        // An empty file is what the deployment mounts when no key is set.
        return $path !== '' && is_readable($path) && filesize($path) > 0;
    }

    /**
     * @param  array<string, string>  $data
     *
     * @throws RuntimeException on a temporary failure, so the job retries
     */
    public function send(string $token, string $title, string $body, array $data): PushResult
    {
        $response = Http::withToken($this->accessToken())
            ->acceptJson()
            ->timeout(15)
            ->post("https://fcm.googleapis.com/v1/projects/{$this->projectId()}/messages:send", [
                'message' => [
                    'token' => $token,
                    'notification' => ['title' => $title, 'body' => $body],
                    'data' => $data,
                    'android' => [
                        'priority' => 'HIGH',
                        'notification' => ['sound' => 'default'],
                    ],
                ],
            ]);

        if ($response->successful()) {
            return PushResult::Sent;
        }

        $code = (string) data_get(
            collect((array) $response->json('error.details', []))
                ->firstWhere('@type', 'type.googleapis.com/google.firebase.fcm.v1.FcmError'),
            'errorCode', '',
        );
        // The app was uninstalled, the token rotated, or it belongs to another project.
        if ($response->status() === 404 || in_array($code, ['UNREGISTERED', 'SENDER_ID_MISMATCH'], true)) {
            return PushResult::InvalidToken;
        }
        if ($response->status() === 429 || $response->serverError()) {
            throw new RuntimeException('Firebase is temporarily unavailable ('.$response->status().').');
        }
        if ($response->status() === 401) {
            Cache::forget($this->tokenCacheKey());
            throw new RuntimeException('Firebase rejected the access token.');
        }
        // Anything else is a request we can't fix by retrying. No token or
        // message text is logged.
        Log::warning('Push notification rejected by Firebase.', ['status' => $response->status(), 'code' => $code]);

        return PushResult::Rejected;
    }

    private function projectId(): string
    {
        $configured = (string) config('services.firebase.project_id');
        if ($configured !== '') {
            return $configured;
        }
        $key = json_decode((string) file_get_contents((string) config('services.firebase.credentials')), true);

        return (string) ($key['project_id'] ?? throw new RuntimeException('The Firebase service account has no project_id.'));
    }

    private function accessToken(): string
    {
        return Cache::remember($this->tokenCacheKey(), now()->addMinutes(50), function (): string {
            $credentials = new ServiceAccountCredentials(self::SCOPE, (string) config('services.firebase.credentials'));
            $token = $credentials->fetchAuthToken()['access_token'] ?? null;

            return is_string($token) && $token !== ''
                ? $token
                : throw new RuntimeException('Could not obtain a Firebase access token.');
        });
    }

    private function tokenCacheKey(): string
    {
        return 'firebase:access-token:'.hash('sha256', (string) config('services.firebase.credentials'));
    }
}
