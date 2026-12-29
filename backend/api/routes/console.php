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

Schedule::command('privacy:maintain')->daily()->withoutOverlapping()->onOneServer();

Schedule::command('security:digest')->dailyAt(config('security.digest_time'))
    ->timezone(config('security.digest_timezone'))->withoutOverlapping()->onOneServer();

Artisan::command('marketplace:expire-subscriptions', function (): void {
    $count = App\Models\MarketplaceSubscription::whereIn('status', ['trialing', 'active'])
        ->where('grace_ends_at', '<=', now())->update(['status' => 'expired']);
    $this->info("Expired {$count} subscriptions. Property records were preserved.");
})->purpose('Expire elapsed subscriptions without deleting or unpublishing properties');
Schedule::command('marketplace:expire-subscriptions')->hourly()->withoutOverlapping()->onOneServer();

Artisan::command('marketplace:subscription-reminders', function (): void {
    App\Models\MarketplaceSubscription::whereIn('status', ['trialing', 'active'])->whereNull('cancelled_at')->whereNull('reminder_sent_at')
        ->where('starts_at', '<=', now())->where('ends_at', '>', now())->where('ends_at', '<=', now()->addDays(3))
        ->chunkById(100, function ($subscriptions): void {
            foreach ($subscriptions as $subscription) {
                Illuminate\Support\Facades\DB::transaction(function () use ($subscription): void {
                    $current = App\Models\MarketplaceSubscription::whereKey($subscription->id)->lockForUpdate()->firstOrFail();
                    if ($current->reminder_sent_at || $current->cancelled_at || ! in_array($current->status, ['trialing', 'active'], true)) return;
                    App\Models\User::findOrFail($current->user_id)->notify(new App\Notifications\SubscriptionRenewalReminder([
                        'subscription' => $current->public_id, 'plan_name' => $current->plan_name, 'ends_at' => $current->ends_at->toIso8601String(),
                    ]));
                    $current->update(['reminder_sent_at' => now()]);
                }, 3);
            }
        });
})->purpose('Send one in-app reminder three days before each subscription period ends');
Schedule::command('marketplace:subscription-reminders')->daily()->withoutOverlapping()->onOneServer();

Artisan::command('marketplace:mock-payment {payment} {status}', function (): void {
    app(App\Services\SubscriptionBillingService::class)->assertSandbox();
    $status = $this->argument('status');
    if (! in_array($status, ['pending', 'paid', 'failed', 'cancelled'], true)) {
        $this->fail('Use pending, paid, failed or cancelled.');
    }
    $payment = App\Models\MarketplacePaymentIntent::where('public_id', $this->argument('payment'))->where('provider', 'mock')->firstOrFail();
    $reference = $payment->provider_reference ?? 'mock-'.$payment->public_id;
    $gateway = new App\Services\MockMarketplaceGateway(new App\Contracts\VerifiedMarketplacePayment(
        $payment->public_id, $reference, $payment->currency, $payment->amount_minor, $status));
    $result = app(App\Services\MarketplacePaymentService::class)->reconcile($payment, $gateway, $reference);
    $this->info('DEVELOPMENT ONLY: '.$result->status.'. No real funds moved.');
})->purpose('Simulate a provider outcome for an explicitly enabled development checkout');

Artisan::command('bookings:check-payments', function (): void {
    $this->info(app(App\Services\BookingPaymentService::class)->reconcileOpenCheckouts().' bookings became paid.');
})->purpose('Ask Flutterwave about recent payment pages whose webhook never arrived');
Schedule::command('bookings:check-payments')->everyTenMinutes()->withoutOverlapping(30)->onOneServer();

Artisan::command('bookings:settle', function (): void {
    $released = app(App\Services\BookingPaymentService::class)->releaseUnpaid(app(App\Services\BookingStatusService::class));
    $due = app(App\Services\BookingSettlementService::class)->announceDuePayouts();
    $this->info("Released {$released} unpaid bookings. {$due} payouts became due.");
})->purpose('Release bookings that were not paid in time and tell staff about payouts that became due');
Schedule::command('bookings:settle')->everyTenMinutes()->withoutOverlapping(30)->onOneServer();

Artisan::command('marketplace:audit-legacy-brokers', function (): void {
    App\Models\User::legacyBrokers()
        ->select(['id', 'status'])->withCount(['properties', 'lodgings'])->chunkById(100, function ($accounts): void {
            $this->table(['Account ID', 'Status', 'Properties', 'Lodgings'], $accounts->map(fn ($user) => [
                $user->id, $user->status, $user->properties_count, $user->lodgings_count,
            ])->all());
        });
})->purpose('List accounts with legacy broker or agent roles for manual review');
