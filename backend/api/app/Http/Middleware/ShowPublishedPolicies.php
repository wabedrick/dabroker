<?php

namespace App\Http\Middleware;

use App\Services\PolicyPages;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/** Keeps unapproved policy pages private. Developers can still read the draft locally. */
class ShowPublishedPolicies
{
    public function __construct(private readonly PolicyPages $policyPages) {}

    public function handle(Request $request, Closure $next): Response
    {
        if ($this->policyPages->published() || app()->isLocal()) {
            return $next($request);
        }

        return response()->view('legal.unpublished', [], 503, ['X-Robots-Tag' => 'noindex']);
    }
}
