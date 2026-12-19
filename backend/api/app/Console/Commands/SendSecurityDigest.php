<?php

namespace App\Console\Commands;

use App\Services\SecurityMonitor;
use Illuminate\Console\Command;

/**
 * Sends super admins a summary of the last 24 hours of security events, so
 * slow trends are seen even when nothing crossed an alert threshold. Quiet
 * days send nothing.
 */
class SendSecurityDigest extends Command
{
    protected $signature = 'security:digest';

    protected $description = 'Send super admins a summary of the last 24 hours of security events';

    public function handle(SecurityMonitor $monitor): int
    {
        $counts = $monitor->countsForLastDay();
        if ($counts === []) {
            $this->info('No security events in the last 24 hours.');

            return self::SUCCESS;
        }

        $lines = [];
        foreach ($counts as $event => $count) {
            $lines[] = number_format($count).' '.SecurityMonitor::EVENTS[$event];
        }
        $body = implode(', ', $lines).'.';
        $monitor->alert('Security summary for the last 24 hours', ucfirst($body));
        $this->info('Sent: '.$body);

        return self::SUCCESS;
    }
}
