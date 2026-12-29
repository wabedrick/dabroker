<?php

namespace App\Mail;

use Illuminate\Bus\Queueable;
use Illuminate\Mail\Mailable;
use Illuminate\Mail\Mailables\Address;
use Illuminate\Mail\Mailables\Content;
use Illuminate\Mail\Mailables\Envelope;

/** Tells the former account holder, in case someone else deleted it. Never queued, so the address is not stored again. */
class AccountDeletedMail extends Mailable
{
    use Queueable;

    public function envelope(): Envelope
    {
        return new Envelope(from: new Address(config('mail.from.address'), 'DaBroker'), subject: 'Your DaBroker account was deleted');
    }

    public function content(): Content
    {
        return new Content(view: 'emails.account-deleted');
    }
}
