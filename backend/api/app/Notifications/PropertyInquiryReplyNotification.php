<?php

namespace App\Notifications;

use App\Models\PropertyInquiry;
use App\Models\PropertyInquiryMessage;
use Illuminate\Bus\Queueable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Notifications\Messages\BroadcastMessage;
use Illuminate\Notifications\Messages\MailMessage;
use Illuminate\Notifications\Notification;
use Illuminate\Support\Str;

class PropertyInquiryReplyNotification extends Notification implements ShouldQueue
{
    use Queueable;

    public function __construct(
        private readonly PropertyInquiry $inquiry,
        private readonly PropertyInquiryMessage $message
    ) {}

    public function via(object $notifiable): array
    {
        $channels = ['database'];

        if ($notifiable->notificationPreference('inquiries.email', true)) {
            $channels[] = 'mail';
        }

        if ($notifiable->notificationPreference('inquiries.push', true)) {
            $channels[] = 'broadcast';
        }

        return $channels;
    }

    public function shouldSend(object $notifiable, string $channel): bool
    {
        return $notifiable->id === $this->inquiry->sender_id
            || ($notifiable->id === $this->inquiry->owner_id && $this->inquiry->managerHasAccess());
    }

    public function toMail(object $notifiable): MailMessage
    {
        $title = $this->inquiry->conversationTitle();
        $mail = (new MailMessage())
            ->markdown('mail.inquiry-reply')
            ->subject('New message about '.$title)
            ->greeting('Hello '.$notifiable->name.',')
            ->line('You have a new message about "'.$title.'".')
            ->line('"'.Str::limit($this->message->message, 160).'"');

        $base = rtrim(trim((string) config('app.frontend_url')), '/');
        $host = strtolower((string) parse_url($base, PHP_URL_HOST));
        if (filter_var($base, FILTER_VALIDATE_URL)
            && in_array(parse_url($base, PHP_URL_SCHEME), ['https', 'http'], true)
            && ! in_array($host, ['localhost', '[::1]', '0.0.0.0'], true)
            && ! str_starts_with($host, '127.')) {
            return $mail->action('View conversation', $base.'/inquiries/'.$this->inquiry->public_id);
        }

        return $mail->line('Open Notifications in DaBroker to read and reply to this message.');
    }

    public function toArray(object $notifiable): array
    {
        return [
            'inquiry_id' => $this->inquiry->public_id,
            'message_id' => $this->message->public_id,
            'property_id' => $this->inquiry->property?->public_id,
            'property_title' => $this->inquiry->conversationTitle(),
            'sender_id' => $this->message->sender_id,
            'sender_name' => $this->message->sender?->name,
            'message_preview' => Str::limit($this->message->message, 160),
        ];
    }

    public function toBroadcast(object $notifiable): BroadcastMessage
    {
        return new BroadcastMessage($this->toArray($notifiable) + [
            'type' => 'property_inquiry.reply',
            'notifiable_id' => $notifiable->id,
        ]);
    }
}
