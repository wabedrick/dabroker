@extends('legal.layout')
@section('title', 'Help and support')
@section('content')
@php($email = config('policies.support_email'))
@if ($email)
<div class="card">
    <p>Write to <a href="mailto:{{ $email }}">{{ $email }}</a>. Include the email address of your account, and the booking or listing number if it is about one.</p>
    <p class="muted">Never send us your password, a sign-in code, or a mobile money PIN. We will not ask for them.</p>
</div>
@endif

<h2>Signing in</h2>
<ul>
    <li><strong>Forgot your password:</strong> choose "Forgot password?" on the sign-in screen. We email you a code.</li>
    <li><strong>No code:</strong> look in your spam folder, check the address, then ask for a new one.</li>
</ul>

<h2>Bookings and payments</h2>
<ul>
    <li><strong>Paying:</strong> open the booking after the host confirms it. If online payment is available, you will see a <strong>Pay</strong> button and a time to pay by.</li>
    <li><strong>Paid but not shown:</strong> mobile money can take a few minutes. Open the booking and check again before paying twice.</li>
    <li><strong>Cancelling:</strong> see the <a href="{{ url('/refund-policy') }}">refund policy</a>.</li>
    <li><strong>Something wrong when you arrive:</strong> open the booking and choose <strong>Report a problem</strong>.</li>
</ul>

<h2>Safety</h2>
<ul>
    <li>Report a listing, person, message or review with <strong>Report</strong> in the app or on the website.</li>
    <li>Block someone from their listing or your conversation with them.</li>
    <li>If you are in danger or have lost money to a scam, contact the police first.</li>
</ul>

<h2>Your account and data</h2>
<ul>
    <li><a href="{{ url('/delete-account') }}">Delete your account</a>, with or without the app.</li>
    <li>Read how we handle your data in the <a href="{{ url('/privacy-policy') }}">privacy policy</a>.</li>
</ul>
@endsection
