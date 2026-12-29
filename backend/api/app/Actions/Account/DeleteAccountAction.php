<?php

namespace App\Actions\Account;

use App\Jobs\EraseDeletedAccountFiles;
use App\Mail\AccountDeletedMail;
use App\Models\AccountDeletion;
use App\Models\User;
use App\Services\SecurityMonitor;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Mail;
use Symfony\Component\HttpKernel\Exception\ConflictHttpException;

/**
 * Erases an account whose holder has already proved who they are. The database
 * work succeeds or fails as a whole. Stored files go afterwards, in a job that
 * keeps trying, because a storage outage must not bring the account back.
 */
class DeleteAccountAction
{
    public function __construct(
        private readonly GetAccountDeletionBlockersAction $getAccountDeletionBlockersAction,
        private readonly CloseAccountCommitmentsAction $closeAccountCommitmentsAction,
        private readonly EraseAccountDataAction $eraseAccountDataAction,
        private readonly SecurityMonitor $securityMonitor,
    ) {}

    public function __invoke(User $user, string $channel): AccountDeletion
    {
        // Doing the same request twice must not fail or erase anything twice.
        if ($done = AccountDeletion::where('user_id', $user->id)->first()) {
            return $done;
        }
        $email = $user->email;

        $deletion = DB::transaction(function () use ($user, $channel): AccountDeletion {
            $account = User::withTrashed()->whereKey($user->id)->lockForUpdate()->firstOrFail();
            if ($done = AccountDeletion::where('user_id', $account->id)->first()) {
                return $done;
            }
            $blockers = ($this->getAccountDeletionBlockersAction)($account);
            throw_if($blockers !== [], ConflictHttpException::class, implode(' ', $blockers));

            ($this->closeAccountCommitmentsAction)($account);
            $deletion = AccountDeletion::create(['user_id' => $account->id, 'channel' => $channel, 'status' => 'files_pending']);
            $deletion->update(['summary' => ($this->eraseAccountDataAction)($account, $deletion)]);

            return $deletion;
        }, 3);

        if ($deletion->wasRecentlyCreated) {
            $this->securityMonitor->record('account.deleted', ['account_id' => $user->id, 'channel' => $channel, 'deletion' => $deletion->public_id]);
            $this->dispatchFileCleanup($deletion);
            $this->confirmByEmail($email);
        }

        return $deletion;
    }

    /** The daily command picks up anything that could not be queued or removed now. */
    private function dispatchFileCleanup(AccountDeletion $deletion): void
    {
        try {
            EraseDeletedAccountFiles::dispatch($deletion->id);
        } catch (\Throwable $error) {
            Log::error('Account file cleanup will be retried later', ['deletion' => $deletion->public_id, 'error_type' => $error::class]);
        }
    }

    private function confirmByEmail(?string $email): void
    {
        if (! $email) {
            return;
        }
        try {
            Mail::to($email)->send(new AccountDeletedMail);
        } catch (\Throwable $error) {
            Log::warning('Account deletion confirmation was not emailed', ['error_type' => $error::class]);
        }
    }
}
