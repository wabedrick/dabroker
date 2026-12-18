<?php

namespace App\Jobs;

use App\Models\User;
use App\Services\Push\FirebasePushSender;
use App\Services\Push\PushResult;
use Illuminate\Bus\Queueable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Bus\Dispatchable;
use Illuminate\Queue\InteractsWithQueue;
use Illuminate\Queue\SerializesModels;
use Throwable;

/** Sends one stored notification to the device signed in to its account. */
class SendPushNotification implements ShouldQueue
{
    use Dispatchable, InteractsWithQueue, Queueable, SerializesModels;

    public int $tries = 3;

    /** @var list<int> */
    public array $backoff = [30, 120];

    /** @param  array<string, string>  $data */
    public function __construct(
        public int $userId,
        public string $title,
        public string $body,
        public array $data,
    ) {}

    public function handle(FirebasePushSender $sender): void
    {
        // Read the token when sending, not when queued: if the account signed
        // out or another account signed in on that phone, nothing is sent.
        $token = User::whereKey($this->userId)->where('status', 'active')->value('device_token');
        if (! is_string($token) || $token === '' || ! FirebasePushSender::configured()) {
            return;
        }

        try {
            $result = $sender->send($token, $this->title, $this->body, $this->data);
        } catch (Throwable $error) {
            // On a real queue the job retries. Run inline (sync queue), a push
            // failure must never fail the request that caused the notification.
            if ($this->job === null || $this->job->getConnectionName() === 'sync') {
                report($error);

                return;
            }
            throw $error;
        }
        if ($result === PushResult::InvalidToken) {
            User::whereKey($this->userId)->where('device_token', $token)->update(['device_token' => null]);
        }
    }
}
