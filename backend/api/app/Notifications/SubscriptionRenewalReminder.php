<?php

namespace App\Notifications;

use Illuminate\Notifications\Notification;

class SubscriptionRenewalReminder extends Notification
{
    public function __construct(private readonly array $details) {}
    public function via(object $notifiable): array { return ['database']; }
    public function toArray(object $notifiable): array
    {
        return ['type' => 'subscription_renewal', 'title' => 'Your subscription period ends soon',
            'message' => 'Renew manually to keep your plan. No automatic charge will be made.', ...$this->details];
    }
}
