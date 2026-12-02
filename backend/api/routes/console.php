<?php

use Illuminate\Foundation\Inspiring;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Schedule;

Artisan::command('inspire', function () {
    $this->comment(Inspiring::quote());
})->purpose('Display an inspiring quote');

Schedule::command('auction:close')->everyMinute()->withoutOverlapping(5)->onOneServer()
    ->onSuccess(fn () => Cache::put('scheduler:last_success', now()->toIso8601String(), now()->addMinutes(10)));

Schedule::command('marketplace:maintain-evidence')->daily()->withoutOverlapping()->onOneServer();

Artisan::command('marketplace:audit-legacy-brokers', function (): void {
    App\Models\User::whereHas('roles', fn ($query) => $query->whereIn('name', ['broker', 'traditional_broker', 'agent']))
        ->select(['id', 'status'])->withCount(['properties', 'lodgings'])->chunkById(100, function ($accounts): void {
            $this->table(['Account ID', 'Status', 'Properties', 'Lodgings'], $accounts->map(fn ($user) => [
                $user->id, $user->status, $user->properties_count, $user->lodgings_count,
            ])->all());
        });
})->purpose('List accounts with legacy broker or agent roles for manual review');
