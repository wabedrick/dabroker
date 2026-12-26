<?php

namespace App\Http\Controllers\API;

use App\Actions\Inquiry\MarkInquiryReadAction;
use App\Actions\Inquiry\SendPropertyInquiryAction;
use App\Http\Controllers\Controller;
use App\Http\Requests\Property\ContactOwnerRequest;
use App\Http\Resources\PropertyInquiryResource;
use App\Models\Property;
use App\Models\PropertyInquiry;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;

class PropertyInquiryController extends Controller
{
    public function index(Request $request): AnonymousResourceCollection
    {
        $userId = $request->user()->id;

        $inquiries = PropertyInquiry::query()
            ->visibleInInbox()
            ->with(['property:id,public_id,title,status', 'booking:id,lodging_id', 'booking.lodging:id,title', 'owner:id,name,preferred_role', 'sender:id,name,preferred_role'])
            ->where(function ($query) use ($userId) {
                $query->where('sender_id', $userId)
                    ->orWhere(fn ($manager) => $manager->managedBy($userId));
            })
            ->latest()
            ->paginate(max(1, min($request->integer('per_page', 15), 100)));

        return PropertyInquiryResource::collection($inquiries);
    }

    public function show(Request $request, PropertyInquiry $inquiry, MarkInquiryReadAction $markRead): PropertyInquiryResource
    {
        $userId = $request->user()->id;

        abort_if(
            $inquiry->sender_id !== $userId && ($inquiry->owner_id !== $userId || ! $inquiry->managerHasAccess()),
            403,
            'You do not have access to this inquiry.'
        );

        $markRead($request->user(), $inquiry);

        return PropertyInquiryResource::make(
            $inquiry->loadMissing([
                'property:id,public_id,title,status', 'booking:id,lodging_id', 'booking.lodging:id,title',
                'owner:id,name,preferred_role',
                'sender:id,name,preferred_role',
                'messages',
            ])
        );
    }

    public function store(ContactOwnerRequest $request, Property $property, SendPropertyInquiryAction $send): JsonResponse
    {
        $inquiry = $send($request->user(), $property, $request->validated());

        return response()->json([
            'message' => 'Inquiry sent to property owner.',
            'data' => [
                'inquiry_id' => $inquiry->public_id,
            ],
        ], 201);
    }
}
