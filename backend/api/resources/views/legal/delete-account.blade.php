@extends('legal.layout')
@section('title', 'Delete your DaBroker account')
@section('content')
@php($years = config('policies.financial_retention_years'))
<p>You can delete your DaBroker account and its data yourself, at any time. You do not need to have the app installed.</p>

<h2>In the app</h2>
<p>Open <strong>Profile</strong>, tap <strong>Delete account</strong>, read what will happen, and enter your password.</p>

<h2 id="request">On this page</h2>
<div class="card">
    @foreach ($errors->all() as $message)
        <p class="error" role="alert">{{ $message }}</p>
    @endforeach
    @if ($email)
        <p>If <strong>{{ $email }}</strong> belongs to a DaBroker account, we have sent it a 6-digit code. It can take a minute to arrive and works for {{ (int) ceil(config('otp.ttl', 300) / 60) }} minutes.</p>
        <form method="post" action="{{ url('/delete-account/confirm') }}">
            @csrf
            <label for="code">Code from the email</label>
            <input id="code" name="code" type="text" inputmode="numeric" autocomplete="one-time-code" pattern="[0-9]{6}" maxlength="6" required>
            <label class="check"><input type="checkbox" name="understood" value="1" required> <span>I understand that my account will be deleted now and cannot be brought back.</span></label>
            <button class="danger" type="submit">Delete my account</button>
        </form>
        <form method="post" action="{{ url('/delete-account/code') }}">
            @csrf
            <input type="hidden" name="restart" value="1">
            <button class="link" type="submit">Use another email or get a new code</button>
        </form>
    @else
        <p>Enter the email address of your account. We will send it a code to check that the account is yours.</p>
        <form method="post" action="{{ url('/delete-account/code') }}">
            @csrf
            <label for="email">Email address</label>
            <input id="email" name="email" type="email" autocomplete="email" maxlength="255" required value="{{ old('email') }}">
            <button type="submit">Send me a code</button>
        </form>
    @endif
</div>
<p>No access to that email any more?@if (config('policies.support_email')) Write to <a href="mailto:{{ config('policies.support_email') }}">{{ config('policies.support_email') }}</a>. @endif We will ask for something that proves the account is yours.</p>

<h2>What is deleted</h2>
<ul>
    <li>Your name, email address, phone number, bio, password and profile photo</li>
    <li>Your property and lodging listings, with their photos and addresses</li>
    <li>Identity and ownership documents you sent us</li>
    <li>Your messages, reviews, saved listings, blocked people and notifications</li>
    <li>Your payout details, signed-in devices and notification tokens</li>
</ul>
<p>Unpaid bookings that have not ended are cancelled, and the other person is told.</p>

<h2>What we keep, and for how long</h2>
<table>
    <tr><th>Record</th><th>How long</th><th>Why</th></tr>
    <tr><td>Bookings, payments, refunds, payouts and auction bids, linked to an anonymous "Deleted user"</td><td>{{ $years }} years</td><td>Accounting, tax and disputes</td></tr>
    <tr><td>Reports about content, and our decisions</td><td>Quoted content for {{ config('policies.closed_report_retention_days') }} days after the report is closed. The decision itself stays without your details.</td><td>Protecting other people from fraud and abuse</td></tr>
    <tr><td>Security logs with account numbers and network addresses</td><td>{{ config('logging.channels.security.days', 90) }} days</td><td>Finding and stopping attacks</td></tr>
</table>
<p>Emails and notifications already sent to other people cannot be taken back.</p>

<h2>When deletion has to wait</h2>
<p>We cannot delete an account while other people's money or commitments depend on it: a paid stay or refund that is not settled, an auction you are leading or that has bids on your property, or an organization that other people still work under. The app and this page tell you what to finish first.@if (config('policies.support_email')) If you cannot finish it, <a href="mailto:{{ config('policies.support_email') }}">contact us</a>.@endif</p>
@endsection
