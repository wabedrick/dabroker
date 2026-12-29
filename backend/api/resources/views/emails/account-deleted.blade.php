<!DOCTYPE html>
<html lang="en">
<body style="font-family: sans-serif; line-height: 1.6; color: #333; max-width: 600px; margin: 0 auto; padding: 20px;">
    <h2>Your DaBroker account was deleted</h2>
    <p>Your account and the personal details in it have been removed. Photos and documents are being removed from storage and may take a few more days.</p>
    <p>We keep payment, refund and payout records without your name for {{ config('policies.financial_retention_years') }} years. <a href="{{ url('/privacy') }}">Our privacy policy</a> explains why.</p>
    <p>If you did not ask for this, contact us now{{ config('policies.support_email') ? ' at '.config('policies.support_email') : '' }}. Someone else may have access to your email or password.</p>
</body>
</html>
