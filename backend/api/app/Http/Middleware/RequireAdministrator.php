<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class RequireAdministrator
{
    public function handle(Request $request, Closure $next): Response
    {
        // A leftover direct permission or preferred role must never grant staff access.
        abort_unless($request->user()?->hasAnyRole(['admin', 'super_admin']), 403, 'Administrator access is required.');

        return $next($request);
    }
}
