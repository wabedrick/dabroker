<?php

namespace Tests\Feature\Auth;

use App\Mail\OtpMail;
use App\Models\Property;
use App\Models\PropertyInquiry;
use App\Models\PropertyInquiryMessage;
use App\Models\User;
use App\Notifications\PropertyInquiryReplyNotification;
use Illuminate\Support\Str;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

class EmailBrandingTest extends TestCase
{
    public static function purposes(): array
    {
        return [
            ['registration', 'Verify Your DaBroker Account'],
            ['password_reset', 'Reset Your DaBroker Password'],
            ['contact', 'Your DaBroker Verification Code'],
        ];
    }

    #[DataProvider('purposes')]
    public function test_codes_render_dabroker_in_sender_subject_and_body_even_with_old_environment_names(string $purpose, string $subject): void
    {
        config(['app.name' => 'Broker App', 'mail.from.name' => 'Broker App', 'mail.from.address' => 'hello@example.test']);
        $mail = new OtpMail('123456', $purpose);
        $this->assertSame($subject, $mail->envelope()->subject);
        $this->assertSame('DaBroker', $mail->envelope()->from->name);
        $html = $mail->render();
        $this->assertStringContainsString('DaBroker', $html);
        $this->assertStringContainsString('123456', $html);
        $this->assertStringNotContainsString('Broker App', $html);
    }

    public function test_framework_notification_email_uses_the_deployed_application_brand(): void
    {
        config(['app.name' => 'DaBroker', 'mail.from.name' => 'DaBroker', 'app.frontend_url' => 'https://example.test']);
        $inquiry = new PropertyInquiry(['public_id' => (string) Str::uuid()]);
        $inquiry->setRelation('property', new Property(['title' => 'Kampala house']));
        $message = new PropertyInquiryMessage(['message' => 'Please arrange a viewing.']);
        $notification = new PropertyInquiryReplyNotification($inquiry, $message);
        $html = (string) $notification->toMail(new User(['name' => 'Owner']))->render();
        $this->assertStringContainsString('DaBroker', $html);
        $this->assertStringContainsString('Kampala house', $html);
        $this->assertStringNotContainsString('Broker App', $html);
        $this->assertStringNotContainsString('Laravel', $html);
    }
}
