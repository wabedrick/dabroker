<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Models\Lodging;
use App\Services\ListingPhotoStorage;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Spatie\MediaLibrary\MediaCollections\Models\Media;

class HostLodgingMediaController extends Controller
{
    public function store(Request $request, Lodging $lodging, ListingPhotoStorage $photos): JsonResponse
    {
        if ($lodging->host_id !== Auth::id()) {
            abort(403, 'Unauthorized');
        }

        $request->validate([
            'file' => ['required', 'file', 'mimes:jpg,jpeg,png,webp', 'max:10240'],
            'caption' => ['nullable', 'string', 'max:120'],
            'upload_id' => ['nullable', 'uuid'],
        ]);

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

    public function order(Request $request, Lodging $lodging, \App\Services\ListingPhotoOrder $order): JsonResponse
    {
        abort_unless($lodging->host_id === Auth::id(), 403);
        $data = $request->validate(['ids' => ['present', 'array', 'list'], 'ids.*' => ['required', 'uuid', 'distinct']]);
        $order->save($lodging, $data['ids']);

        return response()->json(['message' => 'Photo order saved.']);
    }
}
