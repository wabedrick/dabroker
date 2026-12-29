<?php

namespace App\Console\Commands;

use App\Actions\Account\EraseAccountFilesAction;
use App\Models\AccountDeletion;
use App\Models\ContentReport;
use App\Services\SecurityMonitor;
use Illuminate\Console\Command;

class MaintainPrivacy extends Command
{
    protected $signature = 'privacy:maintain';

    protected $description = 'Retry removing files of deleted accounts and erase quoted content in old closed reports';

    public function handle(EraseAccountFilesAction $eraseAccountFilesAction, SecurityMonitor $securityMonitor): int
    {
        $stuck = 0;
        AccountDeletion::query()->where('status', 'files_pending')->eachById(function (AccountDeletion $deletion) use ($eraseAccountFilesAction, &$stuck): void {
            if (! $eraseAccountFilesAction($deletion)) {
                $stuck++;
            }
        });
        if ($stuck > 0) {
            $securityMonitor->alert('Deleted accounts still have files',
                "Files of {$stuck} deleted accounts could not be removed from storage. DaBroker will try again tomorrow. Check that photo and document storage is working.");
        }

        $erased = ContentReport::query()->whereIn('status', ContentReport::CLOSED)
            ->where('updated_at', '<', now()->subDays(max(1, (int) config('policies.closed_report_retention_days'))))
            ->where(fn ($report) => $report->whereNotNull('snapshot')->orWhereNotNull('details'))
            ->update(['snapshot' => null, 'details' => null]);
        $this->info("{$stuck} deleted accounts still have files. Erased the quoted content of {$erased} old reports.");

        return $stuck ? self::FAILURE : self::SUCCESS;
    }
}
