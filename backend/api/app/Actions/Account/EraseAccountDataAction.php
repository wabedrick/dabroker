<?php

namespace App\Actions\Account;

use App\Models\AccountDeletion;
use App\Models\Bid;
use App\Models\Booking;
use App\Models\ContentReport;
use App\Models\HostPayoutAccount;
use App\Models\Lodging;
use App\Models\LodgingRoom;
use App\Models\MarketplaceEvidence;
use App\Models\MarketplaceVerification;
use App\Models\Property;
use App\Models\PropertyInquiry;
use App\Models\PropertyInquiryMessage;
use App\Models\Rating;
use App\Models\Room;
use App\Models\User;
use App\Models\UserBlock;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;
use Spatie\MediaLibrary\MediaCollections\Models\Media;

/**
 * Removes or blanks everything personal that one account stored. Rows that
 * payments, bookings, bids and moderation decisions point to stay, without
 * names, contact details or anything the person wrote.
 *
 * Call inside a transaction. Files are only listed here, for removal later.
 */
class EraseAccountDataAction
{
    public const REMOVED_TEXT = 'This message was deleted.';

    private User $user;

    private AccountDeletion $deletion;

    /** @return array<string, int> how many of each were erased */
    public function __invoke(User $user, AccountDeletion $deletion): array
    {
        $this->user = $user;
        $this->deletion = $deletion;

        $summary = [
            'properties' => $this->eraseProperties(),
            'lodgings' => $this->eraseLodgings(),
            'documents' => $this->eraseVerificationDocuments(),
            'messages' => $this->eraseConversations(),
            'reviews' => $this->eraseReviews(),
        ];
        $this->eraseMedia([User::class => User::withTrashed()->whereKey($user->id)]);
        $this->eraseActivity();
        $this->eraseSignIns();
        $this->anonymizeAccount();

        return [...$summary, 'files' => $deletion->files()->count()];
    }

    private function eraseProperties(): int
    {
        $mine = fn () => Property::withTrashed()->where('owner_id', $this->user->id);
        $ids = $mine()->pluck('id');
        $this->eraseMedia([Property::class => $mine(), Room::class => Room::query()->whereIn('property_id', $ids)]);
        DB::table('property_favorites')->whereIn('property_id', $ids)->orWhere('user_id', $this->user->id)->delete();
        Room::query()->whereIn('property_id', $ids)->update(['description' => null, 'is_available' => false]);
        $mine()->each(function (Property $property): void {
            $property->forceFill([
                ...$this->blankListing(), 'status' => 'pending', 'size' => null, 'house_age' => null, 'nearby_places' => null,
                'video_url' => null, 'virtual_tour_url' => null, 'verified_at' => null,
            ])->saveQuietly();
            $property->trashed() ?: $property->delete();
        });

        return $ids->count();
    }

    private function eraseLodgings(): int
    {
        $mine = fn () => Lodging::withTrashed()->where('host_id', $this->user->id);
        $ids = $mine()->pluck('id');
        $this->eraseMedia([Lodging::class => $mine(), LodgingRoom::class => LodgingRoom::query()->whereIn('lodging_id', $ids)]);
        DB::table('lodging_favorites')->whereIn('lodging_id', $ids)->orWhere('user_id', $this->user->id)->delete();
        LodgingRoom::query()->whereIn('lodging_id', $ids)->update(['description' => null, 'is_available' => false]);
        Rating::query()->where('rateable_type', (new Lodging)->getMorphClass())->whereIn('rateable_id', $ids)->delete();
        $mine()->each(function (Lodging $lodging): void {
            $lodging->forceFill([...$this->blankListing(), 'status' => 'pending', 'rules' => null])->saveQuietly();
            $lodging->trashed() ?: $lodging->delete();
        });

        return $ids->count();
    }

    /** @return array<string, mixed> */
    private function blankListing(): array
    {
        return [
            'title' => 'Deleted listing', 'slug' => 'deleted-'.Str::uuid(), 'description' => null, 'is_available' => false,
            'address' => null, 'postal_code' => null, 'latitude' => null, 'longitude' => null, 'amenities' => null,
            'metadata' => null, 'rejection_reason' => null,
        ];
    }

    private function eraseVerificationDocuments(): int
    {
        $cases = MarketplaceVerification::query()->where('submitted_by', $this->user->id);
        $documents = MarketplaceEvidence::query()->whereIn('verification_id', (clone $cases)->select('id'));
        $count = 0;
        (clone $documents)->each(function (MarketplaceEvidence $document) use (&$count): void {
            $this->queueFile($document->disk, $document->path);
            $count++;
        });
        $documents->delete();
        $cases->update(['status' => 'expired', 'notes' => null, 'decision_reason' => null, 'subject_fingerprint' => null]);
        DB::table('property_organizations')->where('representative_id', $this->user->id)->update(['legal_name' => 'Closed organization']);

        return $count;
    }

    /** The other person keeps their own side of each conversation. */
    private function eraseConversations(): int
    {
        $messages = PropertyInquiryMessage::query()->where('sender_id', $this->user->id)->update(['message' => self::REMOVED_TEXT, 'metadata' => null]);
        PropertyInquiry::query()->where('sender_id', $this->user->id)
            ->update(['message' => self::REMOVED_TEXT, 'metadata' => null, 'contact_value' => null]);
        PropertyInquiry::query()->where(fn (Builder $threads) => $threads->where('sender_id', $this->user->id)->orWhere('owner_id', $this->user->id))
            ->update(['status' => PropertyInquiry::STATUS_CLOSED]);

        return $messages;
    }

    private function eraseReviews(): int
    {
        return Rating::query()->where('user_id', $this->user->id)
            ->orWhere(fn (Builder $about) => $about->where('rateable_type', $this->user->getMorphClass())->where('rateable_id', $this->user->id))
            ->delete();
    }

    private function eraseActivity(): void
    {
        Booking::query()->where('user_id', $this->user->id)->update(['notes' => null]);
        Bid::query()->where('user_id', $this->user->id)->update(['ip_address' => null, 'user_agent' => null]);
        UserBlock::query()->where('blocker_id', $this->user->id)->orWhere('blocked_id', $this->user->id)->delete();
        // An open report keeps its copy until staff have decided it.
        ContentReport::query()->where('subject_user_id', $this->user->id)->whereIn('status', ContentReport::CLOSED)
            ->update(['snapshot' => null, 'details' => null]);
        HostPayoutAccount::query()->where('user_id', $this->user->id)->delete();
        $this->user->notifications()->delete();

        // Decisions stay on record; copies of the person's old details do not.
        DB::table('moderation_logs')->where('moderatable_type', $this->user->getMorphClass())->where('moderatable_id', $this->user->id)
            ->update(['old_values' => null, 'new_values' => null]);
        DB::table('moderation_deletion_requests')->where('target_type', 'user')->where('target_id', $this->user->id)
            ->update(['target_label' => 'Deleted user']);
        foreach (['subject', 'causer'] as $side) {
            DB::table(config('activitylog.table_name', 'activity_log'))->where("{$side}_type", $this->user->getMorphClass())
                ->where("{$side}_id", $this->user->id)->delete();
        }
    }

    private function eraseSignIns(): void
    {
        $this->user->tokens()->delete();
        $this->user->trustedDevices()->delete();
        DB::table('sessions')->where('user_id', $this->user->id)->delete();
        if ($this->user->email) {
            DB::table('password_reset_tokens')->where('email', $this->user->email)->delete();
        }
        $this->user->syncRoles([]);
        $this->user->syncPermissions([]);
    }

    private function anonymizeAccount(): void
    {
        $this->user->forceFill([
            'name' => 'Deleted user', 'email' => null, 'phone' => null, 'country_code' => null, 'bio' => null,
            'metadata' => null, 'notification_preferences' => null, 'device_token' => null, 'preferred_role' => 'buyer',
            'password' => Hash::make(Str::random(64)), 'remember_token' => null, 'status' => 'deleted',
            'last_login_at' => null, 'marketplace_phone_proof' => null, 'marketplace_email_proof' => null,
        ])->save();
        $this->user->trashed() ?: $this->user->delete();
    }

    /** @param  array<class-string, Builder>  $owners */
    private function eraseMedia(array $owners): void
    {
        foreach ($owners as $class => $query) {
            $photos = Media::query()->where('model_type', (new $class)->getMorphClass())->whereIn('model_id', $query->select('id'));
            (clone $photos)->each(fn (Media $photo) => $this->queueFile($photo->disk, $photo->getPathRelativeToRoot()));
            // Through the query, so Media Library does not remove files before the transaction commits.
            $photos->delete();
        }
    }

    private function queueFile(string $disk, string $path): void
    {
        $this->deletion->files()->create(['disk' => $disk, 'path' => $path]);
    }
}
