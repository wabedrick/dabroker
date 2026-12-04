<?php

namespace App\Http\Controllers\API;

use App\Enums\PropertyStatus;
use App\Http\Controllers\Controller;
use App\Http\Requests\Property\ContactOwnerRequest;
use App\Http\Resources\PropertyInquiryResource;
use App\Models\Property;
use App\Models\PropertyInquiry;
use App\Notifications\NewPropertyInquiryNotification;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\DB;

class PropertyInquiryController extends Controller
{
    public function index(Request $request): AnonymousResourceCollection
    {
        $userId = $request->user()->id;

        $inquiries = PropertyInquiry::query()
            ->with(['property:id,public_id,title,status', 'owner:id,name,preferred_role', 'sender:id,name,preferred_role'])
            ->where(function ($query) use ($userId) {
                $query->where('sender_id', $userId)
                    ->orWhere(fn ($manager) => $manager->managedBy($userId));
            })
            ->latest()
            ->paginate((int) $request->integer('per_page', 15));

        return PropertyInquiryResource::collection($inquiries);
    }

    public function show(Request $request, PropertyInquiry $inquiry): PropertyInquiryResource
    {
        $userId = $request->user()->id;

        abort_if(
            $inquiry->sender_id !== $userId && ($inquiry->owner_id !== $userId || ! $inquiry->managerHasAccess()),
            403,
            'You do not have access to this inquiry.'
        );

        if ($inquiry->sender_id === $userId && is_null($inquiry->buyer_read_at)) {
            $inquiry->forceFill(['buyer_read_at' => now()])->save();
        } elseif ($inquiry->owner_id === $userId && is_null($inquiry->read_at)) {
            $inquiry->forceFill(['read_at' => now()])->save();
        }

        return PropertyInquiryResource::make(
            $inquiry->loadMissing([
                'property:id,public_id,title,status',
                'owner:id,name,preferred_role',
                'sender:id,name,preferred_role',
                'messages',
            ])
        );
    }

    public function store(ContactOwnerRequest $request, Property $property): JsonResponse
    {
        abort_if($property->status !== PropertyStatus::Approved, 422, 'Only approved properties can be contacted.');
        abort_if($property->owner_id === $request->user()->id, 422, 'You cannot contact your own listing.');

        $data = $request->validated();
        $contactMethod = $data['contact_method'] ?? 'app';
        $sender = $request->user();
        $contactValue = $contactMethod === 'app' ? null : ($data['contact_value'] ?? $sender->{$contactMethod});

        $inquiry = DB::transaction(function () use ($property, $sender, $data, $contactMethod, $contactValue) {
            $message = [
                'sender_id' => $sender->id,
                'message' => $data['message'],
                'metadata' => $data['metadata'] ?? null,
            ];
            $inquiry = PropertyInquiry::create([
                ...$message,
                'property_id' => $property->id,
                'owner_id' => $property->owner_id,
                'contact_method' => $contactMethod,
                'contact_value' => $contactValue,
                'status' => PropertyInquiry::STATUS_OPEN,
                'buyer_read_at' => now(),
            ]);
            $inquiry->messages()->create($message);
            abort_unless($inquiry->managerHasAccess(), 409, 'The listing currently has no authorized contact.');
            $property->owner->notify(new NewPropertyInquiryNotification($inquiry));
            app(\App\Services\ListingPromotionService::class)->record($property, 'enquiries', $sender->id);

            return $inquiry;
        }, 3);

        Log::info('property_inquiry.submitted', [
            'inquiry_id' => $inquiry->public_id,
            'property_id' => $property->public_id,
            'sender_id' => $request->user()->id,
        ]);

        return response()->json([
            'message' => 'Inquiry sent to property owner.',
            'data' => [
                'inquiry_id' => $inquiry->public_id,
            ],
        ], 201);
    }
}
