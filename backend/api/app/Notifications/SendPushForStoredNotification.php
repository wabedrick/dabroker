<?php

namespace App\Notifications;

use App\Jobs\SendPushNotification;
use App\Models\User;
use App\Services\Push\FirebasePushSender;
use Illuminate\Notifications\DatabaseNotification;
use Illuminate\Notifications\Events\NotificationSent;
use Illuminate\Support\Str;

/**
 * Every notification stored in an account's inbox is also pushed to the
 * phone signed in to that account, with the same title and text, unless the
 * person switched that kind of push off.
 */
class SendPushForStoredNotification
{
    /** Preference keys for notification families people can mute. */
    private const PREFERENCES = ['inquiry' => 'inquiries.push', 'favorite' => 'favorites.push'];

    public function handle(NotificationSent $event): void
    {
        if ($event->channel !== 'database' || ! $event->response instanceof DatabaseNotification) {
            return;
        }
        $user = $event->notifiable;
        if (! $user instanceof User || ! FirebasePushSender::configured()) {
            return;
        }
        // A model built in memory (for example just created) may not carry
        // every column; strict mode refuses to read those, so reload it.
        if (! array_key_exists('device_token', $user->getAttributes())) {
            $user = User::query()->find($user->getKey());
        }
        if (! $user?->device_token) {
            return;
        }

        $summary = NotificationPresenter::summary($event->response->type, $event->response->data);
        $preference = self::PREFERENCES[Str::before($summary['type'], '.')] ?? null;
        if ($preference && ! $user->notificationPreference($preference, true)) {
            return;
        }

        $target = $summary['target'];
        SendPushNotification::dispatch(
            $user->id,
            Str::limit($summary['title'], 100),
            Str::limit($summary['body'], 240),
            array_filter([
                'type' => $summary['type'],
                'kind' => is_array($target) ? (string) ($target['kind'] ?? '') : '',
                'id' => is_array($target) ? (string) ($target['id'] ?? '') : '',
            ], fn (string $value): bool => $value !== ''),
        )->afterCommit();
    }
}
