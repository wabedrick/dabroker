<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Notifications\BookingStatusChangedNotification;
use App\Notifications\NewBookingNotification;
use App\Notifications\NewPropertyInquiryNotification;
use App\Notifications\PropertyInquiryReplyNotification;
use App\Notifications\SubscriptionRenewalReminder;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Notifications\DatabaseNotification;

/** The signed-in account's notification inbox. */
class NotificationInboxController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $page = $request->user()->notifications()->latest()->paginate(20);

        return response()->json([
            'data' => $page->getCollection()->map(fn (DatabaseNotification $item) => $this->present($item))->values(),
            'meta' => [
                'current_page' => $page->currentPage(),
                'last_page' => $page->lastPage(),
                'total' => $page->total(),
            ],
        ])->header('Cache-Control', 'private, no-store');
    }

    public function read(Request $request, string $id): JsonResponse
    {
        $notification = $request->user()->notifications()->whereKey($id)->firstOrFail();
        $notification->markAsRead();

        return response()->json(['data' => $this->present($notification)]);
    }

    public function readAll(Request $request): JsonResponse
    {
        $request->user()->unreadNotifications()->update(['read_at' => now()]);

        return response()->json(['message' => 'All notifications marked as read.']);
    }

    /**
     * One shape for every entry. Notifications stored before titles and
     * targets were recorded are mapped from their original fields.
     */
    private function present(DatabaseNotification $item): array
    {
        $data = $item->data;
        [$type, $title, $body, $target] = match ($item->type) {
            NewBookingNotification::class => [
                'booking.requested', 'New booking request', $data['message'] ?? '',
                isset($data['booking_id']) ? ['kind' => 'booking', 'id' => $data['booking_id']] : null,
            ],
            BookingStatusChangedNotification::class => [
                'booking.status', 'Booking update', $data['message'] ?? '',
                isset($data['booking_id']) ? ['kind' => 'booking', 'id' => $data['booking_id']] : null,
            ],
            NewPropertyInquiryNotification::class => [
                'inquiry.received',
                'New enquiry'.(isset($data['property_title']) ? ' about '.$data['property_title'] : ''),
                $data['message_preview'] ?? '',
                isset($data['inquiry_id']) ? ['kind' => 'inquiry', 'id' => $data['inquiry_id']] : null,
            ],
            PropertyInquiryReplyNotification::class => [
                'inquiry.reply',
                'New message'.(isset($data['sender_name']) ? ' from '.$data['sender_name'] : ''),
                $data['message_preview'] ?? '',
                isset($data['inquiry_id']) ? ['kind' => 'inquiry', 'id' => $data['inquiry_id']] : null,
            ],
            SubscriptionRenewalReminder::class => [
                'subscription.renewal', $data['title'] ?? 'Subscription update', $data['message'] ?? '',
                isset($data['subscription']) ? ['kind' => 'subscription', 'id' => $data['subscription']] : null,
            ],
            default => [$data['type'] ?? 'general', $data['title'] ?? 'Update', $data['body'] ?? '', $data['target'] ?? null],
        };

        return [
            'id' => $item->id,
            'type' => $data['type'] ?? $type,
            'title' => $data['title'] ?? $title,
            'body' => $data['body'] ?? $body,
            'target' => $data['target'] ?? $target,
            'read_at' => $item->read_at?->toIso8601String(),
            'created_at' => $item->created_at?->toIso8601String(),
        ];
    }
}
