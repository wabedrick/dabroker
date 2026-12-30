<?php

use App\Http\Middleware\RequestId;
use App\Http\Middleware\SecurityHeadersMiddleware;
use App\Http\Middleware\ThrottleEachRoute;
use App\Providers\AuthServiceProvider;
use App\Providers\BroadcastServiceProvider;
use App\Services\ErrorMonitor;
use App\Services\SecurityMonitor;
use Illuminate\Foundation\Application;
use Illuminate\Foundation\Configuration\Exceptions;
use Illuminate\Foundation\Configuration\Middleware;
use Illuminate\Http\Request;
use Symfony\Component\HttpKernel\Exception\HttpExceptionInterface;

return Application::configure(basePath: dirname(__DIR__))
    ->withRouting(
        api: __DIR__ . '/../routes/api.php',
        web: __DIR__ . '/../routes/web.php',
        commands: __DIR__ . '/../routes/console.php',
        health: '/up',
    )
    ->withMiddleware(function (Middleware $middleware): void {
        $middleware->statefulApi();
        $middleware->alias(['throttle' => ThrottleEachRoute::class]);
        $middleware->prepend(RequestId::class);
        $middleware->append(SecurityHeadersMiddleware::class);
    })
    ->withExceptions(function (Exceptions $exceptions): void {
        // Tell super admins about unexpected faults. Laravel still logs them as usual.
        $exceptions->report(fn (Throwable $e) => resolve(ErrorMonitor::class)->notice($e));

        // Record refused requests as security events, then render them as usual.
        $exceptions->render(function (HttpExceptionInterface $e, Request $request) {
            $event = match ($e->getStatusCode()) {
                403 => 'access.denied',
                429 => 'rate_limit.exceeded',
                default => null,
            };
            if ($event !== null) {
                resolve(SecurityMonitor::class)->record($event, [], $request);
            }

            return null;
        });
    })
    ->withProviders([
        AuthServiceProvider::class,
        BroadcastServiceProvider::class,
    ])
    ->create();
