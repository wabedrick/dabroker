<?php

namespace App\Console\Commands;

use App\Actions\Account\DeleteAccountAction;
use App\Models\User;
use Illuminate\Console\Command;
use Symfony\Component\HttpKernel\Exception\ConflictHttpException;

/**
 * For people who ask support to delete their account because they cannot do it
 * themselves. It erases exactly what their own button would, and waits for the
 * same unfinished stays, refunds and auctions.
 */
class EraseAccount extends Command
{
    protected $signature = 'account:erase {id : The account number} {--email= : The email address of the account, to be sure it is the right one}';

    protected $description = 'Erase an account for its holder, after staff have checked who is asking';

    public function handle(DeleteAccountAction $deleteAccountAction): int
    {
        $account = User::withTrashed()->find($this->argument('id'));
        if (! $account || ! hash_equals(mb_strtolower((string) $account->email), mb_strtolower(trim((string) $this->option('email'))))) {
            $this->error('No account has that number and email address. Nothing was erased.');

            return self::FAILURE;
        }
        if (! $this->confirm('This cannot be undone. Have you checked that the account holder is asking?')) {
            $this->line('Nothing was erased.');

            return self::FAILURE;
        }
        try {
            $deletion = $deleteAccountAction($account, 'support');
        } catch (ConflictHttpException $reason) {
            $this->error('Not yet. '.$reason->getMessage());

            return self::FAILURE;
        }
        $this->info("Erased. Reference {$deletion->public_id}.");

        return self::SUCCESS;
    }
}
