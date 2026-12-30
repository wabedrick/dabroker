<?php

namespace App\Services;

use Illuminate\Support\Facades\Cache;
use Throwable;

/**
 * Tells super admins about faults that would otherwise only reach a log file.
 *
 * The alert names the kind of fault and where it happened. It never quotes the
 * message, which can hold what somebody typed. The same fault is announced once
 * an hour, and no more than a few faults an hour, so an outage does not flood
 * anyone. If the database is down no alert can be sent, so an outside service
 * must also watch the /ready address.
 */
class ErrorMonitor
{
    private const PER_HOUR = 5;

    public function __construct(private readonly SecurityMonitor $securityMonitor) {}

    public function notice(Throwable $error): void
    {
        if (! config('security.server_error_alerts')) {
            return;
        }
        try {
            $place = basename($error->getFile()).':'.$error->getLine();
            if (! Cache::add('error-alert:'.sha1($error::class.$place), true, now()->addHour())) {
                return;
            }
            $hour = 'error-alerts:'.now()->format('YmdH');
            Cache::add($hour, 0, now()->addHours(2));
            if (Cache::increment($hour) > self::PER_HOUR) {
                return;
            }
            $this->securityMonitor->alert('Server error',
                class_basename($error)." at {$place}. Details are in the server log (storage/logs). You are told about the same error once an hour.");
        } catch (Throwable) {
            // The fault itself is already being logged. Watching it must not cause another.
        }
    }
}
