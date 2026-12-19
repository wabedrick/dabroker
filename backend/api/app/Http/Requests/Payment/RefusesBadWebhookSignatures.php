<?php

namespace App\Http\Requests\Payment;

use App\Services\SecurityMonitor;

/** Refuses a webhook whose signature fails, and records it as a security event. */
trait RefusesBadWebhookSignatures
{
    abstract protected function webhookProvider(): string;

    protected function refuse(string $reason): never
    {
        resolve(SecurityMonitor::class)->record('webhook.signature_rejected', [
            'provider' => $this->webhookProvider(),
            'reason' => $reason,
        ]);
        abort(401);
    }
}
