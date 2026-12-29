<?php

namespace App\Providers;

use Illuminate\Cache\RateLimiting\Limit;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Http\Request;
use Illuminate\Mail\Markdown;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Support\Facades\Event;
use Illuminate\Support\Facades\URL;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    /**
     * Register any application services.
     */
    public function register(): void
    {
        // Verification delivery uses Laravel mail configured through MAIL_* settings.
    }

    /**
     * Bootstrap any application services.
     */
    public function boot(): void
    {
        Event::listen(
            \Illuminate\Notifications\Events\NotificationSent::class,
            \App\Notifications\SendPushForStoredNotification::class,
        );

        // Dynamically set APP_URL and storage URL based on request in local environment
        // This ensures images work regardless of the IP address used to access the API
        if ($this->app->environment('local') && request()->server->has('HTTP_HOST')) {
            $host = request()->getSchemeAndHttpHost();
            config(['app.url' => $host]);
            config(['filesystems.disks.public.url' => $host . '/storage']);
        }

        // Emails quote what people typed; escape it so it cannot add links or images.
        Markdown::withSecuredEncoding();

        RateLimiter::for('manage-listings', fn (Request $request) => $request->isMethodSafe()
            ? Limit::perMinute(config('marketplace.manage_reads_per_minute'))->by('manage:read:'.$request->user()?->id)
            : Limit::perMinute(config('marketplace.manage_writes_per_minute'))->by('manage:write:'.$request->user()?->id));

        // The daily limit stops one account flooding staff with reports.
        RateLimiter::for('reports', fn (Request $request) => [
            Limit::perMinute(5)->by('reports:minute:'.$request->user()?->id),
            Limit::perDay(30)->by('reports:day:'.$request->user()?->id),
        ]);

        RateLimiter::for('browse', function (Request $request) {
            $user = $request->user('sanctum');

            return $user
                ? Limit::perMinute(config('marketplace.browse_per_minute_user'))->by('browse:user:'.$user->id)
                : Limit::perMinute(config('marketplace.browse_per_minute_guest'))->by('browse:ip:'.$request->ip());
        });

        if (config('app.force_https')) {
            URL::forceScheme('https');
        }

        $isProduction = $this->app->environment('production');

        Model::preventLazyLoading(! $isProduction);
        Model::preventSilentlyDiscardingAttributes(! $isProduction);
        Model::preventAccessingMissingAttributes(! $isProduction);
        Model::shouldBeStrict(! $isProduction);

        // Register SQLite math functions for distance calculations
        try {
            if (\Illuminate\Support\Facades\DB::connection()->getDriverName() === 'sqlite') {
                $pdo = \Illuminate\Support\Facades\DB::connection()->getPdo();
                $pdo->sqliteCreateFunction('acos', 'acos', 1);
                $pdo->sqliteCreateFunction('cos', 'cos', 1);
                $pdo->sqliteCreateFunction('radians', 'deg2rad', 1);
                $pdo->sqliteCreateFunction('sin', 'sin', 1);
            }
        } catch (\Exception $e) {
            // Ignore if database connection fails
        }
    }
}
