<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Http\Requests\Lodging\ReorderLodgingPhotosRequest;
use App\Http\Requests\Lodging\UploadLodgingPhotoRequest;
use App\Models\Lodging;
use App\Services\ListingPhotoStorage;
use Illuminate\Http\JsonResponse;
use Illuminate\Support\Facades\Auth;
use Spatie\MediaLibrary\MediaCollections\Models\Media;

class HostLodgingMediaController extends Controller
{
    public function store(UploadLodgingPhotoRequest $request, Lodging $lodging, ListingPhotoStorage $photos): JsonResponse
    {

        try {
            $media = $photos->store($lodging, $request->file('file'), $request->input('caption'), $request->input('upload_id'));

            return response()->json([
                'message' => 'Media uploaded successfully.',
                'data' => $this->formatMedia($media),
            ], 201);
        } catch (\Illuminate\Validation\ValidationException|\Symfony\Component\HttpKernel\Exception\HttpExceptionInterface $e) {
            throw $e;
        } catch (\Throwable $e) {
            \Illuminate\Support\Facades\Log::error('Lodging media upload failed: '.$e->getMessage(), ['exception' => $e]);

            return response()->json([
                'message' => 'Upload failed. Please try again later.',
            ], 500);
        }
    }

    public function destroy(Lodging $lodging, string $media): JsonResponse
    {
        if ($lodging->host_id !== Auth::id()) {
            abort(403, 'Unauthorized');
        }

        $lodging->media()->where('collection_name', 'gallery')->where('uuid', $media)->first()?->delete();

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
            'url' => $media->getUrl(),
            'thumbnail_url' => $media->getUrl(),
            'mime_type' => $media->mime_type,
            'size' => $media->size,
            'caption' => $media->getCustomProperty('caption'),
        ];
    }

    public function order(ReorderLodgingPhotosRequest $request, Lodging $lodging, \App\Services\ListingPhotoOrder $order): JsonResponse
    {
        $data = $request->validated();
        $order->save($lodging, $data['ids']);

        return response()->json(['message' => 'Photo order saved.']);
    }
}
