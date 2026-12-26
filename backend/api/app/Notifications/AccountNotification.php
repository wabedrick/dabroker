<?php

namespace App\Notifications;

use App\Models\User;
use Illuminate\Bus\Queueable;
use Illuminate\Notifications\Notification;
use Illuminate\Support\Facades\DB;

/**
 * An in-app notification shown in the account's notification inbox.
 *
 * Every entry carries the same shape so clients can render and open it
 * without knowing each event: a machine `type`, a short `title`, a readable
 * `body`, and an optional `target` naming what to open.
 */
class AccountNotification extends Notification
{
    use Queueable;

    /**
     * @param  array{kind: string, id: string}|null  $target
     */
    public function __construct(
        public readonly string $eventType,
        public readonly string $title,
        public readonly string $body,
        public readonly ?array $target = null,
    ) {}

    public function via(object $notifiable): array
    {
        return ['database'];
    }

    public function toArray(object $notifiable): array
    {
        return [
            'type' => $this->eventType,
            'title' => $this->title,
            'body' => $this->body,
            'target' => $this->target,
        ];
    }

    /** @return array{kind: string, id: string} */
    public static function target(string $kind, string|int $id): array
    {
        return ['kind' => $kind, 'id' => (string) $id];
    }

    /**
     * Notifies one account once the surrounding transaction commits, so a
     * rolled-back change never leaves a notification behind.
     */
    public static function send(?User $recipient, self $notification): void
    {
        if ($recipient === null) {
            return;
        }
        DB::afterCommit(fn () => $recipient->notify($notification));
    }

    /**
     * Notifies active staff holding any of [$roles], except the account that
     * caused the event (an administrator does not need to hear about their
     * own submission).
     *
     * With [$skipUnread], an account that has not read an earlier notification of
     * the same type about the same target is not told again.
     *
     * @param  list<string>  $roles
     */
    public static function staff(self $notification, array $roles = ['admin', 'super_admin'], ?int $exceptUserId = null, bool $skipUnread = false): void
    {
        DB::afterCommit(function () use ($notification, $roles, $exceptUserId, $skipUnread): void {
            User::query()
                ->where('status', 'active')
                ->whereHas('roles', fn ($query) => $query->whereIn('name', $roles))
                ->when($exceptUserId, fn ($query) => $query->whereKeyNot($exceptUserId))
                ->chunkById(100, fn ($users) => $users
                    ->reject(fn (User $user) => $skipUnread && $notification->isUnreadFor($user))
                    ->each->notify($notification));
        });
    }

    private function isUnreadFor(User $user): bool
    {
        return $user->unreadNotifications()
            ->where('data->type', $this->eventType)
            ->where('data->target->id', $this->target['id'] ?? null)
            ->exists();
    }
}
