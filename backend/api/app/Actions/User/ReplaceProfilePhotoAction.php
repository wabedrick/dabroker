<?php

namespace App\Actions\User;

use App\Models\User;
use App\Services\ListingPhotoStorage;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

/**
 * Saves a small re-encoded copy as the account's only photo. Re-encoding drops
 * hidden data, such as the position where the photo was taken.
 */
class ReplaceProfilePhotoAction
{
    private const MAX_EDGE = 640;

    public function __construct(private readonly ListingPhotoStorage $photos) {}

    public function __invoke(User $user, UploadedFile $upload): User
    {
        $disk = config('photos.disk', 'public');
        abort_unless(config("filesystems.disks.{$disk}.visibility") === 'public', 503,
            'Photo storage is unavailable. Please contact support.');
        $photo = $this->photos->reencode($upload->getRealPath(), self::MAX_EDGE);

        try {
            return DB::transaction(function () use ($user, $photo): User {
                $locked = User::whereKey($user->id)->lockForUpdate()->firstOrFail();
                $locked->addMedia($photo['path'])
                    ->preservingOriginal()
                    ->usingName('Profile photo')
                    ->usingFileName(Str::uuid().'.webp')
                    ->toMediaCollection('avatar');

                return $locked;
            });
        } finally {
            if (is_file($photo['path'])) {
                unlink($photo['path']);
            }
        }
    }
}
