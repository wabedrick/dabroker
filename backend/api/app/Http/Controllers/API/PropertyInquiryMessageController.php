<?php

namespace App\Http\Controllers\API;

use App\Actions\Inquiry\MarkInquiryReadAction;
use App\Actions\Inquiry\ReplyToInquiryAction;
use App\Http\Controllers\Controller;
use App\Http\Requests\Property\SendInquiryMessageRequest;
use App\Http\Resources\PropertyInquiryMessageResource;
use App\Models\PropertyInquiry;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class PropertyInquiryMessageController extends Controller
{
    public function store(SendInquiryMessageRequest $request, PropertyInquiry $inquiry, ReplyToInquiryAction $reply): JsonResponse
    {
        $message = $reply($request->user(), $inquiry, $request->validated());

        return response()->json([
            'message' => 'Reply sent.',
            'data' => new PropertyInquiryMessageResource($message),
        ], 201);
    }

    public function markRead(Request $request, PropertyInquiry $inquiry, MarkInquiryReadAction $markRead): JsonResponse
    {
        $user = $request->user();
        abort_unless($user->id === $inquiry->sender_id || ($user->id === $inquiry->owner_id && $inquiry->managerHasAccess()), 403);
        $markRead($user, $inquiry);

        return response()->json([
            'message' => 'Conversation marked as read.',
        ]);
    }
}
