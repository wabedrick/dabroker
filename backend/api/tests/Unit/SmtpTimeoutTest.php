<?php

namespace Tests\Unit;

use Symfony\Component\Mailer\Transport\Smtp\EsmtpTransport;
use Tests\TestCase;

class SmtpTimeoutTest extends TestCase
{
    public function test_smtp_transport_uses_the_configured_finite_timeout(): void
    {
        config([
            'mail.mailers.smtp.url' => null,
            'mail.mailers.smtp.scheme' => 'smtp',
            'mail.mailers.smtp.host' => '127.0.0.1',
            'mail.mailers.smtp.port' => 2525,
            'mail.mailers.smtp.username' => null,
            'mail.mailers.smtp.password' => null,
        ]);

        $timeout = config('mail.mailers.smtp.timeout');
        $this->assertIsInt($timeout);
        $this->assertGreaterThan(0, $timeout);
        $transport = app('mail.manager')->mailer('smtp')->getSymfonyTransport();
        $this->assertInstanceOf(EsmtpTransport::class, $transport);
        $this->assertSame((float) $timeout, $transport->getStream()->getTimeout());
    }
}
