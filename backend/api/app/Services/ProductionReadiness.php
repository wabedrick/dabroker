<?php

namespace App\Services;

use App\Models\User;
use Closure;
use Illuminate\Database\Migrations\Migrator;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Throwable;

/**
 * Checks a running server's setup. It names settings but never shows their values,
 * and its only write is one small file in each storage place, removed straight away.
 */
class ProductionReadiness
{
    public const OK = 'ok';

    public const WARN = 'warning';

    public const FAIL = 'fail';

    /** Background jobs older than this mean that no worker is running. */
    private const STUCK_JOB_MINUTES = 15;

    public function __construct(private readonly PolicyPages $policyPages, private readonly Migrator $migrator) {}

    /** @return list<array{name: string, result: string, detail: string}> */
    public function results(): array
    {
        $checks = [
            'Environment' => fn (): array => app()->isProduction() ? $this->ok('APP_ENV is production') : $this->fail('Set APP_ENV=production'),
            'Debug mode' => fn (): array => config('app.debug') ? $this->fail('Set APP_DEBUG=false') : $this->ok('Off'),
            'Web address' => $this->address(...),
            'Website and API addresses' => $this->websiteAddress(...),
            'Database' => function (): array {
                DB::select('SELECT 1');

                return config('database.default') === 'sqlite' ? $this->warn('Works, but sqlite is not meant for production') : $this->ok('Connected');
            },
            'Database changes' => $this->migrations(...),
            'Cache' => $this->cache(...),
            'Photo storage' => fn (): array => $this->storage((string) config('photos.disk')),
            'Document storage' => fn (): array => $this->storage((string) config('marketplace.evidence_disk')),
            'Background jobs' => $this->queue(...),
            'Scheduled tasks' => fn (): array => Cache::get('scheduler:last_success') ? $this->ok('Ran in the last 10 minutes') : $this->fail('No sign of them in the last 10 minutes. Check cron or schedule:work'),
            'Email' => $this->mail(...),
            'Phone notifications' => fn (): array => is_readable((string) config('services.firebase.credentials')) ? $this->ok('Firebase key found') : $this->warn('FIREBASE_CREDENTIALS is not a readable file, so no push notifications are sent'),
            'Sessions' => fn (): array => config('session.secure') && config('session.http_only') ? $this->ok('Cookies are protected') : $this->fail('Set SESSION_SECURE_COOKIE=true and SESSION_HTTP_ONLY=true'),
            'Allowed websites' => fn (): array => in_array('*', config('cors.allowed_origins'), true) ? $this->fail('CORS_ALLOWED_ORIGINS must not be *') : $this->ok('No wildcard'),
            'Logs' => $this->logs(...),
            'Backups' => $this->backups(...),
            'Error alerts' => fn (): array => match (true) {
                in_array('slack', $this->logChannels(), true) && (bool) config('logging.channels.slack.url') => $this->ok('Sent to Slack'),
                (bool) config('security.server_error_alerts') => $this->ok('Super admins are told in the app. Also have an outside service watch /ready'),
                default => $this->warn('Server errors are only written to a file, so nobody is told about them'),
            },
            'Saved configuration' => fn (): array => app()->configurationIsCached() && app()->routesAreCached() ? $this->ok('Cached') : $this->warn('Run php artisan optimize after every change'),
            'Demo accounts' => fn (): array => User::whereIn('email', ['admin@example.com', 'demo.host@example.com'])->exists() ? $this->fail('An account from the demo seeders exists. Its password is public, so suspend it') : $this->ok('None'),
            'Policy pages' => $this->policies(...),
            'Test payments' => fn (): array => config('marketplace.sandbox_billing') || config('marzpay.sandbox_enabled') ? $this->fail('Turn sandbox billing off') : $this->ok('Off'),
            'Online payments' => $this->onlinePayments(...),
            'Plans and promotions' => fn (): array => config('marketplace.digital_purchases_enabled') ? $this->fail('Set MARKETPLACE_DIGITAL_PURCHASES_ENABLED=false. Google Play Billing is not built') : $this->ok('Not sold'),
        ];

        $results = [];
        foreach ($checks as $name => $check) {
            $results[] = ['name' => $name, ...$this->run($check)];
        }

        return $results;
    }

    /** @param  Closure(): array{result: string, detail: string}  $check */
    private function run(Closure $check): array
    {
        try {
            return $check();
        } catch (Throwable $error) {
            // The message could quote an address or a credential, so only its kind is shown.
            return $this->fail('Did not work ('.class_basename($error).')');
        }
    }

    private function address(): array
    {
        $url = (string) config('app.url');
        if (! str_starts_with($url, 'https://')) {
            return $this->fail('APP_URL must start with https://');
        }

        // Fails when the certificate is wrong or out of date.
        return Http::timeout(10)->get(rtrim($url, '/').'/up')->successful()
            ? $this->ok('Answers over HTTPS with a valid certificate')
            : $this->fail('APP_URL does not answer correctly');
    }

    /** A website on another address than the API needs all of these to agree, or signing in fails. */
    private function websiteAddress(): array
    {
        $website = rtrim((string) config('app.frontend_url'), '/');
        $host = strtolower((string) parse_url($website, PHP_URL_HOST));
        if (! str_starts_with($website, 'https://') || $host === '') {
            return $this->fail('Set FRONTEND_URL to the website, starting with https://');
        }
        $api = strtolower((string) parse_url((string) config('app.url'), PHP_URL_HOST));
        if ($host === $api) {
            return $this->ok('The website and API share one address');
        }
        $problems = array_keys(array_filter([
            'CORS_ALLOWED_ORIGINS must include the website' => ! in_array($website, config('cors.allowed_origins'), true),
            'SANCTUM_STATEFUL_DOMAINS must include the website, without https://' => ! in_array($host, array_map('trim', config('sanctum.stateful')), true),
            'SESSION_DOMAIN must cover both addresses' => ! $this->covers((string) config('session.domain'), $host) || ! $this->covers((string) config('session.domain'), $api),
        ]));

        return $problems === [] ? $this->ok('They work together') : $this->fail(implode('. ', $problems));
    }

    private function covers(string $domain, string $host): bool
    {
        $domain = strtolower(ltrim($domain, '.'));

        return $domain !== '' && ($host === $domain || str_ends_with($host, '.'.$domain));
    }

    private function onlinePayments(): array
    {
        if (str_starts_with(trim((string) config('flutterwave.secret_key')), 'FLWSECK_TEST-')) {
            return $this->fail('FLUTTERWAVE_SECRET_KEY is a test key. Remove it');
        }

        return config('flutterwave.live_enabled') ? $this->warn('ON. Guests can be charged real money') : $this->ok('Off');
    }

    private function backups(): array
    {
        $marker = (string) config('security.backup_marker');
        if (! is_file($marker)) {
            return $this->fail('No backup has been recorded. Set up deploy/backup.sh');
        }

        return filemtime($marker) > now()->subHours(26)->timestamp ? $this->ok('Made in the last 26 hours') : $this->fail('The last one is over 26 hours old');
    }

    private function migrations(): array
    {
        $files = array_keys($this->migrator->getMigrationFiles([...$this->migrator->paths(), database_path('migrations')]));
        $waiting = count(array_diff($files, $this->migrator->getRepository()->getRan()));

        return $waiting === 0 ? $this->ok('Up to date') : $this->fail("{$waiting} waiting. Back up, then run php artisan migrate --force");
    }

    private function cache(): array
    {
        if (config('cache.default') === 'array') {
            return $this->fail('CACHE_STORE=array forgets everything after each request');
        }
        $key = 'production-check:'.Str::uuid();
        Cache::put($key, true, 30);

        return Cache::pull($key) === true ? $this->ok('Works') : $this->fail('Did not keep a value');
    }

    private function storage(string $name): array
    {
        $disk = Storage::disk($name);
        $path = 'production-check-'.Str::uuid().'.txt';
        try {
            $works = $disk->put($path, 'check') && $disk->get($path) === 'check';
        } finally {
            $disk->delete($path);
        }

        return $works ? $this->ok('Can save and read files') : $this->fail('Cannot save files');
    }

    private function queue(): array
    {
        $connection = (string) config('queue.default');
        if (in_array($connection, ['sync', 'null'], true)) {
            return $this->fail("QUEUE_CONNECTION={$connection} does not run jobs in the background");
        }
        if ($connection === 'database') {
            $oldest = DB::table((string) config('queue.connections.database.table', 'jobs'))->whereNull('reserved_at')->min('available_at');
            if ($oldest !== null && $oldest < now()->subMinutes(self::STUCK_JOB_MINUTES)->timestamp) {
                return $this->fail('Jobs have waited over '.self::STUCK_JOB_MINUTES.' minutes. Check that the worker is running');
            }
        }
        $failed = DB::table((string) config('queue.failed.table', 'failed_jobs'))->count();

        return $failed > 0 ? $this->warn("{$failed} failed. See php artisan queue:failed") : $this->ok('Moving');
    }

    private function mail(): array
    {
        $mailer = (string) config('mail.default');
        if (in_array($mailer, ['log', 'array'], true)) {
            return $this->fail("MAIL_MAILER={$mailer} sends nothing. Password resets and sign-in codes need email");
        }
        $unset = fn (mixed $value): bool => blank($value) || str_contains((string) $value, 'example.com');
        if ($unset(config('mail.from.address')) || ($mailer === 'smtp' && $unset(config('mail.mailers.smtp.host')))) {
            return $this->fail('Set MAIL_HOST and MAIL_FROM_ADDRESS');
        }

        return $this->ok('Set up. Reset a password to prove that it arrives');
    }

    private function logs(): array
    {
        if (config('logging.default') === 'single' || in_array('single', $this->logChannels(), true)) {
            return $this->warn('One log file grows for ever. Set LOG_STACK=daily');
        }
        $level = config('logging.channels.daily.level');

        return $level === 'debug' ? $this->warn('Set LOG_LEVEL=warning') : $this->ok('Old logs are removed');
    }

    /** @return list<string> */
    private function logChannels(): array
    {
        $default = (string) config('logging.default');

        return $default === 'stack' ? array_map('trim', (array) config('logging.channels.stack.channels')) : [$default];
    }

    private function policies(): array
    {
        if ($missing = $this->policyPages->missing()) {
            return $this->fail('Not published. Set '.implode(', ', $missing));
        }

        return $this->policyPages->published() ? $this->ok('Published') : $this->fail('Not published. Read them, then set POLICIES_APPROVED_VERSION='.config('policies.version'));
    }

    private function ok(string $detail): array
    {
        return ['result' => self::OK, 'detail' => $detail];
    }

    private function warn(string $detail): array
    {
        return ['result' => self::WARN, 'detail' => $detail];
    }

    private function fail(string $detail): array
    {
        return ['result' => self::FAIL, 'detail' => $detail];
    }
}
