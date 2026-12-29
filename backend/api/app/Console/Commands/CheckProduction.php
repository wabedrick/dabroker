<?php

namespace App\Console\Commands;

use App\Services\ProductionReadiness;
use Illuminate\Console\Command;

class CheckProduction extends Command
{
    protected $signature = 'production:check';

    protected $description = 'Check that this server is set up for the public, without showing any secret';

    public function handle(ProductionReadiness $productionReadiness): int
    {
        $results = $productionReadiness->results();
        $this->table(['Check', 'Result', 'Detail'], array_map(fn (array $row): array => [$row['name'], strtoupper($row['result']), $row['detail']], $results));
        $this->line('Check by hand: backups can be restored, a password reset email arrives, and a photo opens on a phone.');
        $failed = count(array_filter($results, fn (array $row): bool => $row['result'] === ProductionReadiness::FAIL));
        if ($failed > 0) {
            $this->error("{$failed} checks failed.");

            return self::FAILURE;
        }
        $this->info('No check failed.');

        return self::SUCCESS;
    }
}
