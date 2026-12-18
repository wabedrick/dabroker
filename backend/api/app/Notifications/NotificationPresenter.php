<?php

namespace App\Notifications;

/**
 * One shape (type, title, body, target) for every stored notification, used
 * by the inbox and by push delivery so both always say the same thing.
 * Notifications stored before titles and targets were recorded are mapped
 * from their original fields.
 */
final class NotificationPresenter
{
    /**
     * @param  array<string, mixed>  $data
     * @return array{type: string, title: string, body: string, target: array{kind: string, id: string}|null}
     */
    public static function summary(string $class, array $data): array
    {
        [$type, $title, $body, $target] = match ($class) {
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
            'type' => (string) ($data['type'] ?? $type),
            'title' => (string) ($data['title'] ?? $title),
            'body' => (string) ($data['body'] ?? $body),
            'target' => $data['target'] ?? $target,
        ];
    }
}
