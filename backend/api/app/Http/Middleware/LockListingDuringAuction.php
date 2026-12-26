<?php

namespace App\Http\Middleware;

use App\Models\Property;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * While people are bidding on a property, its owner cannot change, pause or
 * delete it, or touch its photos and rooms. Staff can still step in.
 */
class LockListingDuringAuction
{
    public function handle(Request $request, Closure $next): Response
    {
        $property = $request->route('property');
        if (! $request->isMethodSafe() && $property instanceof Property
            && (int) $property->owner_id === (int) $request->user()?->id) {
            abort_if($property->auctions()->running()->exists(), 409,
                'This property has a live auction. You can change it when the auction ends.');
        }

        return $next($request);
    }
}
