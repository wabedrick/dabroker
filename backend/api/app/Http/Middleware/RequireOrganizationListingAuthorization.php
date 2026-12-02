<?php

namespace App\Http\Middleware;

use App\Models\Booking;
use App\Models\Lodging;
use App\Models\Property;
use App\Services\MarketplaceVerificationService;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class RequireOrganizationListingAuthorization
{
    public function __construct(private readonly MarketplaceVerificationService $verification) {}

    public function handle(Request $request, Closure $next): Response
    {
        $listing = $request->route('property') ?? $request->route('lodging');
        $booking = $request->route('booking');
        if ($booking instanceof Booking) {
            $listing = $booking->lodging;
        }

        if (($listing instanceof Property || $listing instanceof Lodging) && $listing->property_organization_id) {
            abort_unless($this->verification->organizationCanList($listing->propertyOrganization, $request->user()), 403);
        }

        return $next($request);
    }
}
