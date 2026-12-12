<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Http\Requests\Property\UploadPropertyMediaRequest;
use App\Models\Property;
use App\Services\ListingPhotoStorage;
use Illuminate\Http\JsonResponse;
use Spatie\MediaLibrary\MediaCollections\Models\Media;

class OwnerPropertyMediaController extends Controller
{
    public function store(UploadPropertyMediaRequest $request, Property $property, ListingPhotoStorage $photos): JsonResponse
    {
        $this->authorize('update', $property);

        try {
            $media = $photos->store($property, $request->file('file'), $request->input('caption'), $request->input('upload_id'));

            return response()->json([
                'message' => 'Photo uploaded successfully.',
                'data' => $this->formatMedia($media),
            ], 201);
        } catch (\Illuminate\Validation\ValidationException|\Symfony\Component\HttpKernel\Exception\HttpExceptionInterface $e) {
            throw $e;
        } catch (\Throwable $e) {
            \Illuminate\Support\Facades\Log::error('Property media upload failed: '.$e->getMessage(), ['exception' => $e]);

            return response()->json([
                'message' => 'Upload failed. Please try again later.',
            ], 500);
        }
    }

    public function destroy(Property $property, string $media): JsonResponse
    {
        $this->authorize('update', $property);

        $property->media()->where('collection_name', 'gallery')->where('uuid', $media)->first()?->delete();

        return response()->json([
            'message' => 'Media removed from gallery.',
        ]);
    }

    /**
     * @return array<string, mixed>
     */
    private function formatMedia(Media $media): array
    {
        return [
            'id' => $media->uuid,
            'name' => $media->name,
            'caption' => $media->getCustomProperty('caption'),
            'url' => $media->getFullUrl(),
            'thumbnail_url' => $media->getFullUrl(),
        ];
    }

    public function order(\Illuminate\Http\Request $request, Property $property, \App\Services\ListingPhotoOrder $order): JsonResponse
    {
        $this->authorize('update', $property);
        $data = $request->validate(['ids' => ['present', 'array', 'list'], 'ids.*' => ['required', 'uuid', 'distinct']]);
        $order->save($property, $data['ids']);

        return response()->json(['message' => 'Photo order saved.']);
    }
}
