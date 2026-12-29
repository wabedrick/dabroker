<?php

namespace App\Services;

use App\Notifications\AccountNotification;
use Illuminate\Http\Request;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Log;
use Throwable;

/**
 * Records security-relevant events in the security log, counts them for the
 * daily summary, and alerts super admins when one spikes.
 *
 * Entries carry who and where (account id, address, route), never secrets,
 * passwords, tokens, codes or what someone typed as their sign-in name.
 * Monitoring must never break the request it watches, so failures here are
 * written to the main log and swallowed.
 */
class SecurityMonitor
{
    /** Every event recorded, with the wording used in the daily summary. */
    public const EVENTS = [
        'auth.login_failed' => 'failed sign-ins',
        'auth.account_locked' => 'accounts locked after repeated failed sign-ins',
        'auth.password_reset' => 'passwords reset',
        'account.deleted' => 'accounts deleted by their holders',
        'account.deletion_refused' => 'account deletions refused for a wrong password or code',
        'rate_limit.exceeded' => 'requests refused for going over a rate limit',
        'access.denied' => 'requests refused as not allowed',
        'webhook.signature_rejected' => 'payment webhooks refused for a bad signature',
        'admin.sign_in_code_rejected' => 'wrong administrator sign-in codes',
        'admin.device_trusted' => 'administrator devices trusted to skip the sign-in code',
        'admin.privilege_granted' => 'admin roles granted',
        'admin.privilege_removed' => 'admin roles removed',
        'admin.account_status_changed' => 'account status changes by admins',
    ];

    private const BUCKET_TTL_HOURS = 26;

    /** @param  array<string, mixed>  $context */
    public function record(string $event, array $context = [], ?Request $request = null): void
    {
        try {
            Log::channel('security')->warning($event, $context + $this->requestContext($request));
            $this->count($event);
        } catch (Throwable $error) {
            Log::warning('Security event could not be recorded', ['event' => $event, 'error_type' => $error::class]);
        }
    }

    /** Sends an in-app and push alert to every active super admin. */
    public function alert(string $title, string $body): void
    {
        try {
            AccountNotification::staff(new AccountNotification('security.alert', $title, $body), ['super_admin']);
        } catch (Throwable $error) {
            Log::warning('Security alert could not be sent', ['error_type' => $error::class]);
        }
    }

    /**
     * How many times each event was recorded in the 24 whole hours before
     * [$until], skipping events that did not happen.
     *
     * @return array<string, int>
     */
    public function countsForLastDay(?Carbon $until = null): array
    {
        $until = ($until ?? now())->copy()->startOfHour();
        $counts = [];
        foreach (array_keys(self::EVENTS) as $event) {
            $total = 0;
            for ($hour = 1; $hour <= 24; $hour++) {
                $total += (int) Cache::get($this->hourKey($event, $until->copy()->subHours($hour)), 0);
            }
            if ($total > 0) {
                $counts[$event] = $total;
            }
        }

        return $counts;
    }

    private function count(string $event): void
    {
        $hourKey = $this->hourKey($event, now());
        Cache::add($hourKey, 0, now()->addHours(self::BUCKET_TTL_HOURS));
        Cache::increment($hourKey);

        $threshold = (int) (config('security.alert_thresholds')[$event] ?? 0);
        if ($threshold < 1) {
            return;
        }
        $window = max(1, (int) config('security.alert_window_minutes', 10));
        $windowKey = 'security:window:'.$event.':'.intdiv(now()->timestamp, $window * 60);
        Cache::add($windowKey, 0, now()->addMinutes($window * 2));
        if (Cache::increment($windowKey) < $threshold) {
            return;
        }
        $cooldown = max(1, (int) config('security.alert_cooldown_minutes', 60));
        if (Cache::add('security:alerted:'.$event, true, now()->addMinutes($cooldown))) {
            $this->alert('Security alert: unusual activity',
                "{$threshold} or more ".self::EVENTS[$event]." in {$window} minutes. Details are in the security log on the server (storage/logs/security-*.log).");
        }
    }

    private function hourKey(string $event, Carbon $time): string
    {
        return 'security:count:'.$event.':'.$time->copy()->utc()->format('YmdH');
    }

    /** @return array<string, mixed> */
    private function requestContext(?Request $request): array
    {
        $request ??= request();
        if ($request->route() === null && app()->runningInConsole()) {
            return ['source' => 'console'];
        }

        return array_filter([
            'user_id' => $request->user('sanctum')?->getKey(),
            'ip' => $request->ip(),
            'method' => $request->method(),
            'path' => '/'.ltrim($request->path(), '/'),
            'user_agent' => mb_substr((string) $request->userAgent(), 0, 160),
        ], fn ($value) => $value !== null && $value !== '');
    }
}
