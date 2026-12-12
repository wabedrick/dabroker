<?php

namespace App\Services;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;
use Spatie\MediaLibrary\HasMedia;

class ListingPhotoOrder
{
    public function save(Model&HasMedia $listing, array $ids): void
    {
        DB::transaction(function () use ($listing, $ids) {
            $listing->newQuery()->whereKey($listing->getKey())->lockForUpdate()->firstOrFail();
            $photos = $listing->media()->where('collection_name', 'gallery')->lockForUpdate()->get()->keyBy('uuid');
            if (count($ids) !== $photos->count() || count(array_unique($ids)) !== count($ids) || array_diff($ids, $photos->keys()->all())) {
                throw ValidationException::withMessages(['ids' => 'Refresh the gallery and include each current photo exactly once.']);
            }
            foreach ($ids as $index => $id) {
                $photos[$id]->forceFill(['order_column' => $index + 1])->save();
            }
        }, 3);
    }
}
