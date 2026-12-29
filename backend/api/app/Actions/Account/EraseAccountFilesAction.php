<?php

namespace App\Actions\Account;

use App\Models\AccountDeletion;
use App\Models\AccountDeletionFile;
use Illuminate\Support\Facades\Storage;
use RuntimeException;

/** Removes the stored files of an erased account. Returns whether none are left. */
class EraseAccountFilesAction
{
    public function __invoke(AccountDeletion $deletion): bool
    {
        $deletion->files()->each(function (AccountDeletionFile $file): void {
            try {
                $disk = Storage::disk($file->disk);
                // Already gone counts as done, so a repeated attempt can finish.
                if ($disk->exists($file->path) && ! $disk->delete($file->path)) {
                    throw new RuntimeException('Storage refused the deletion.');
                }
                $file->delete();
            } catch (\Throwable $error) {
                $file->update(['attempts' => $file->attempts + 1, 'last_error' => class_basename($error)]);
            }
        });

        if ($deletion->files()->exists()) {
            return false;
        }
        $deletion->update(['status' => 'completed', 'completed_at' => $deletion->completed_at ?? now()]);

        return true;
    }
}
