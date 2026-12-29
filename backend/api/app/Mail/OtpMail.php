<?php

namespace App\Mail;

use Illuminate\Bus\Queueable;
use Illuminate\Mail\Mailable;
use Illuminate\Mail\Mailables\Address;
use Illuminate\Mail\Mailables\Content;
use Illuminate\Mail\Mailables\Envelope;
use Illuminate\Queue\SerializesModels;

class OtpMail extends Mailable
{
    use Queueable, SerializesModels;

    public function __construct(
        public string $code,
        public string $purpose
    ) {}

    public function envelope(): Envelope
    {
        $subject = match ($this->purpose) {
            'registration' => 'Verify Your DaBroker Account',
            'password_reset' => 'Reset Your DaBroker Password',
            'account_deletion' => 'Confirm Deleting Your DaBroker Account',
            'admin_login' => 'Your DaBroker Sign-in Code',
            default => 'Your DaBroker Verification Code',
        };

        return new Envelope(
            from: new Address(config('mail.from.address'), 'DaBroker'),
            subject: $subject,
        );
    }

    public function content(): Content
    {
        return new Content(
            view: 'emails.otp',
        );
    }
}
