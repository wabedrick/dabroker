<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Http\Requests\Property\AiPropertySearchRequest;
use App\Http\Resources\PropertyResource;
use App\Services\AiPropertySearchService;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;

class AiPropertySearchController extends Controller
{
    public function __invoke(AiPropertySearchRequest $request, AiPropertySearchService $service): AnonymousResourceCollection
    {
        $validated = $request->validated();

        $page = (int) ($validated['page'] ?? 1);
        $perPage = (int) ($validated['per_page'] ?? 15);

        $result = $service->search(
            $request,
            trim($validated['query']),
            $page,
            $perPage,
            $request->user()?->id
        );

        return PropertyResource::collection($result['paginator'])
            ->additional([
                'meta' => [
                    'ai' => $result['ai'],
                ],
            ]);
    }
}
