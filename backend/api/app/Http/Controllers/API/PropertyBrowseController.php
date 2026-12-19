<?php

namespace App\Http\Controllers\API;

use App\Enums\PropertyStatus;
use App\Http\Controllers\Controller;
use App\Http\Resources\PropertyResource;
use App\Models\Property;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class PropertyBrowseController extends Controller
{
    public function promoted(Request $request): JsonResponse
    {
        $data = $request->validate(['placement' => 'sometimes|in:featured,homepage']);
        $placement = $data['placement'] ?? 'featured';
        $query = Property::query()->whereHas('promotions', fn ($q) => $q->current()->where('placement', $placement)
            ->whereColumn('listing_promotions.user_id', 'properties.owner_id'));
        $this->applyFilters($query, $request);
        if ($request->filled('q')) {
            $term = '%'.$request->string('q')->toString().'%';
            $query->where(fn ($q) => $q->where('title', 'like', $term)->orWhere('city', 'like', $term)->orWhere('description', 'like', $term));
        }
        $this->applyFavoriteFlag($query, $request->user('sanctum')?->id);
        $items = new \Illuminate\Database\Eloquent\Collection;
        $query->with(['media', 'owner.roles', 'owner.latestOwnerIdentity', 'ownershipReview', 'propertyOrganization'])
            ->chunk(50, function ($properties) use ($items): bool {
                foreach ($properties as $property) {
                    if (app(\App\Services\ListingPromotionService::class)->eligible($property)) {
                        $items->push($property);
                        if ($items->count() === 3) {
                            return false;
                        }
                    }
                }

                return true;
            });
        foreach ($items as $property) {
            $property->setAttribute('owner_identity_verified', $property->owner && app(\App\Services\MarketplaceVerificationService::class)->propertyOwnerApproval($property->owner) !== null);
            $property->setAttribute('promotion_label', 'Featured');
            if ($request->user('sanctum')?->id !== $property->owner_id) {
                \App\Models\ListingPromotion::current()->where('property_id', $property->id)->where('placement', $placement)->increment('impressions');
            }
        }

        return PropertyResource::collection($items)->response()->header('Cache-Control', 'private, no-store');
    }

    public function index(Request $request): JsonResponse
    {
        $perPage = (int) $request->integer('per_page', 15);
        $perPage = max(1, min($perPage, 50));
        $userId = $request->user('sanctum')?->id;

        if ($request->filled('q')) {
            try {
                $scoutBuilder = Property::search((string) $request->query('q'));

                $scoutBuilder->query(function (Builder $builder) use ($request, $userId): void {
                    $this->applyFilters($builder, $request); // DB filters
                    $this->applyFavoriteFlag($builder, $userId);
                });
                // Matching, visibility priority and pagination share one authoritative DB query.
                $paginator = app(\Laravel\Scout\Engines\DatabaseEngine::class)->paginateUsingDatabase(
                    $scoutBuilder, $perPage, 'page', \Illuminate\Pagination\LengthAwarePaginator::resolveCurrentPage()
                );
            } catch (\Exception $e) {
                // Keep basic keyword search available if Scout's database query fails.
                $query = Property::query()->approved();
                $this->applyFilters($query, $request);
                $this->applyFavoriteFlag($query, $userId);

                $searchTerms = array_filter(explode(' ', (string) $request->query('q')));

                $query->where(function ($q) use ($searchTerms) {
                    foreach ($searchTerms as $term) {
                        $q->where(function ($innerQ) use ($term) {
                            $innerQ->where('title', 'like', "%{$term}%")
                                ->orWhere('city', 'like', "%{$term}%")
                                ->orWhere('description', 'like', "%{$term}%")
                                ->orWhere('type', 'like', "%{$term}%")
                                ->orWhere('category', 'like', "%{$term}%");
                        });
                    }
                });

                $paginator = $query->with(['propertyOrganization', 'ownershipReview', 'owner.roles', 'owner.latestOwnerIdentity', 'media'])->paginate($perPage);
            }
        } else {
            $query = Property::query()->approved();
            $this->applyFilters($query, $request);
            $this->applyFavoriteFlag($query, $userId);
            $paginator = $query->with(['propertyOrganization', 'ownershipReview', 'owner.roles', 'owner.latestOwnerIdentity', 'media'])->paginate($perPage);
        }

        $paginator->getCollection()->loadMissing(['propertyOrganization', 'ownershipReview', 'owner.roles', 'owner.latestOwnerIdentity', 'media']);
        foreach ($paginator->getCollection() as $property) {
            $property->setAttribute('owner_identity_verified', $property->owner && app(\App\Services\MarketplaceVerificationService::class)->propertyOwnerApproval($property->owner) !== null);
        }
        $paginator->setCollection(app(\App\Services\ListingPromotionService::class)->arrange($paginator->getCollection(), $userId));

        return PropertyResource::collection($paginator)->response()->header('Cache-Control', 'private, no-store');
    }

    public function show(Request $request, Property $property): JsonResponse
    {
        $user = $request->user('sanctum');

        $canBypassStatus = $user && ($user->id === $property->owner_id || $user->hasAnyRole(['admin', 'super_admin']));

        if (! $canBypassStatus) {
            abort_if($property->status !== PropertyStatus::Approved || ! $property->is_available, 404);
        }

        if ($userId = $user?->id) {
            $property->loadExists([
                'favoritedBy as is_favorited' => fn ($query) => $query->where('user_id', $userId),
            ]);
        }

        $property->load(['priceHistory', 'rooms']);

        $similarProperties = Property::query()
            ->approved()
            ->where('is_available', true)
            ->with(['propertyOrganization', 'ownershipReview', 'media'])
            ->where('id', '!=', $property->id)
            ->where(function ($query) use ($property) {
                $query->where('city', $property->city)
                    ->orWhere('type', $property->type)
                    ->orWhereBetween('price', [$property->price * 0.8, $property->price * 1.2]);
            })
            ->limit(5)
            ->get();

        $property->loadMissing(['propertyOrganization', 'ownershipReview', 'owner.roles', 'owner.latestOwnerIdentity', 'media']);
        $property->setAttribute('identity_checks', app(\App\Services\MarketplaceVerificationService::class)->publicIdentityChecks($property));
        app(\App\Services\ListingPromotionService::class)->record($property, 'views', $user?->id);

        return (new PropertyResource($property))->additional([
            'similar_properties' => PropertyResource::collection($similarProperties),
        ])->response()->header('Cache-Control', 'private, no-store');
    }

    private function applyFilters(Builder $builder, Request $request): Builder
    {
        $builder->approved()->where('is_available', true);

        foreach (['type', 'category', 'city', 'state', 'country'] as $field) {
            if ($request->filled($field)) {
                $builder->where($field, $request->query($field));
            }
        }

        if ($request->filled('price_min') || $request->filled('price_max')) {
            $minPrice = $request->filled('price_min') ? (float) $request->query('price_min') : null;
            $maxPrice = $request->filled('price_max') ? (float) $request->query('price_max') : null;
            $requestCurrency = $request->query('currency', 'UGX');
            $exchangeRate = config('app.exchange_rate_usd_ugx', 3800); // Default approx rate

            $builder->where(function ($query) use ($requestCurrency, $minPrice, $maxPrice, $exchangeRate) {
                if ($requestCurrency === 'UGX') {
                    $usdMin = $minPrice !== null ? $minPrice / $exchangeRate : null;
                    $usdMax = $maxPrice !== null ? $maxPrice / $exchangeRate : null;

                    $query->where(function ($q) use ($minPrice, $maxPrice) {
                        $q->where('currency', 'UGX');
                        if ($minPrice !== null) {
                            $q->where('price', '>=', $minPrice);
                        }
                        if ($maxPrice !== null) {
                            $q->where('price', '<=', $maxPrice);
                        }
                    })->orWhere(function ($q) use ($usdMin, $usdMax) {
                        $q->where('currency', 'USD');
                        if ($usdMin !== null) {
                            $q->where('price', '>=', $usdMin);
                        }
                        if ($usdMax !== null) {
                            $q->where('price', '<=', $usdMax);
                        }
                    });
                } else {
                    $ugxMin = $minPrice !== null ? $minPrice * $exchangeRate : null;
                    $ugxMax = $maxPrice !== null ? $maxPrice * $exchangeRate : null;

                    $query->where(function ($q) use ($minPrice, $maxPrice) {
                        $q->where('currency', 'USD');
                        if ($minPrice !== null) {
                            $q->where('price', '>=', $minPrice);
                        }
                        if ($maxPrice !== null) {
                            $q->where('price', '<=', $maxPrice);
                        }
                    })->orWhere(function ($q) use ($ugxMin, $ugxMax) {
                        $q->where('currency', 'UGX');
                        if ($ugxMin !== null) {
                            $q->where('price', '>=', $ugxMin);
                        }
                        if ($ugxMax !== null) {
                            $q->where('price', '<=', $ugxMax);
                        }
                    });
                }
            });
        }

        if ($request->filled('available_from')) {
            $builder->whereDate('available_from', '<=', $request->query('available_from'));
        }

        if ($request->filled('amenities')) {
            $amenities = is_string($request->query('amenities'))
                ? explode(',', $request->query('amenities'))
                : (array) $request->query('amenities');

            foreach ($amenities as $amenity) {
                $builder->whereJsonContains('amenities', $amenity);
            }
        }

        if ($request->filled('lat') && $request->filled('lng') && $request->filled('radius_km')) {
            $this->applyBoundingBoxFilter(
                $builder,
                (float) $request->query('lat'),
                (float) $request->query('lng'),
                (float) $request->query('radius_km')
            );
        }

        $sort = $request->query('sort', 'recent');
        app(\App\Services\PropertySearchRanking::class)->apply($builder, $sort === 'recent');

        match ($sort) {
            'price_asc' => $builder->orderBy('price', 'asc'),
            'price_desc' => $builder->orderBy('price', 'desc'),
            'nearest' => $request->filled('lat') && $request->filled('lng') && $request->filled('radius_km')
                ? $builder->orderBy('distance', 'asc')
                : $builder->latest('published_at')->latest('created_at'),
            default => $builder->latest('published_at')->latest('created_at'),
        };
        $builder->orderBy('properties.id', 'desc');

        return $builder;
    }

    private function applyFavoriteFlag(Builder $builder, ?int $userId = null): void
    {
        if (! $userId) {
            return;
        }

        $builder->withExists([
            'favoritedBy as is_favorited' => fn ($query) => $query->where('user_id', $userId),
        ]);
    }

    private function applyBoundingBoxFilter(Builder $builder, float $lat, float $lng, float $radiusKm): void
    {
        $degreeRadius = $radiusKm / 111;

        $builder->whereBetween('latitude', [$lat - $degreeRadius, $lat + $degreeRadius])
            ->whereBetween('longitude', [$lng - $degreeRadius, $lng + $degreeRadius]);

        $driver = $builder->getConnection()->getDriverName();
        $least = $driver === 'sqlite' ? 'min' : 'least';
        $greatest = $driver === 'sqlite' ? 'max' : 'greatest';

        $haversine = "( 6371 * acos( {$least}(1.0, {$greatest}(-1.0, cos( radians(?) ) * cos( radians( latitude ) ) * cos( radians( longitude ) - radians(?) ) + sin( radians(?) ) * sin( radians( latitude ) ) )) ) )";

        if (empty($builder->getQuery()->columns)) {
            $builder->select('properties.*');
        }
        $builder->selectRaw("{$haversine} AS distance", [$lat, $lng, $lat])
            ->whereRaw("{$haversine} < ?", [$lat, $lng, $lat, $radiusKm]);
    }
}
