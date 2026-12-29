<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Routing\Middleware\ThrottleRequests;

/**
 * Counts "throttle:5,1" separately for each route. Laravel otherwise adds up
 * every such route a person uses, so a few failed sign-ins also used up the
 * password reset, and a few chat messages blocked an enquiry. Named limits and
 * limits with a prefix still share a count where that is wanted.
 */
class ThrottleEachRoute extends ThrottleRequests
{
    public function handle($request, Closure $next, $maxAttempts = 60, $decayMinutes = 1, $prefix = '')
    {
        // Laravel recognises a named limit only when nothing follows the name.
        if ($this->limiter->limiter($maxAttempts) !== null) {
            return parent::handle($request, $next, $maxAttempts);
        }
        if ($prefix === '' && ($route = $request->route())) {
            $prefix = implode('|', $route->methods()).' '.$route->uri().' ';
        }

        return parent::handle($request, $next, $maxAttempts, $decayMinutes, $prefix);
    }
}
