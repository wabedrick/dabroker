<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class EnsureActiveAccount
{
    public function handle(Request $request, Closure $next): Response
    {
        abort_unless($request->user()?->status === 'active', 403, 'Account is inactive.');

        abort_unless($request->user()?->email && $request->user()?->email_verified_at, 403, 'Email verification is required.');

        return $next($request);
    }
}
