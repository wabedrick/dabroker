<?php

namespace App\Jobs;

use App\Actions\Account\EraseAccountFilesAction;
use App\Models\AccountDeletion;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;

/** Removes an erased account's photos and documents, trying again if storage is down. */
class EraseDeletedAccountFiles implements ShouldQueue
{
    use Queueable;

    public int $tries = 5;

    /** @var list<int> */
    public array $backoff = [60, 300, 1800, 7200];

    public function __construct(public int $deletionId) {}

    public function handle(EraseAccountFilesAction $eraseAccountFilesAction): void
    {
        $deletion = AccountDeletion::find($this->deletionId);
        if ($deletion && ! $eraseAccountFilesAction($deletion) && $this->attempts() < $this->tries) {
            // The last failure is left for the daily privacy:maintain command.
            $this->release($this->backoff[$this->attempts() - 1] ?? 7200);
        }
    }
}
