@extends('legal.layout')
@section('title', 'Privacy policy')
@section('content')
<p class="muted">Last updated {{ config('policies.version') }}</p>
<p>This policy explains what the DaBroker app and website collect, why, who receives it, and what you can do about it.</p>

<h2>What we collect</h2>
<table>
    <tr><th>Data</th><th>Why</th></tr>
    <tr><td>Name, email address, phone number, password (stored only in scrambled form), country, and the role you choose</td><td>To run and protect your account</td></tr>
    <tr><td>Profile photo and bio, if you add them</td><td>To show other people who they are dealing with</td></tr>
    <tr><td>Listings: descriptions, prices, photos, address and map position</td><td>To show your property or accommodation. Hidden data in photos, such as where they were taken, is removed.</td></tr>
    <tr><td>Messages, enquiries, reviews, reports and saved listings</td><td>To provide those features and look into complaints</td></tr>
    <tr><td>Bookings, bids, payment status and references</td><td>To manage stays, auctions, refunds and payouts. Card and mobile money details go to the payment provider, not to us.</td></tr>
    <tr><td>Payout account name and number, if you host</td><td>To pay you</td></tr>
    <tr><td>Identity and ownership documents, if you ask to be verified or to bid</td><td>To prevent fraud. Only authorized staff can open them.</td></tr>
    <tr><td>Your phone's location, only when you allow it and only while you use the app</td><td>To show places near you and fill in a listing's position. We do not track you in the background.</td></tr>
    <tr><td>Notification token, network address, and device or browser type</td><td>To deliver notifications and protect accounts</td></tr>
</table>
<p>Fingerprint or face unlock happens on your phone. We never receive that data. We do not show third-party adverts, use advertising trackers, or sell personal data.</p>

<h2>Who receives it</h2>
<ul>
    <li><strong>Other people on DaBroker</strong> see your name, photo, bio, listings and reviews. A host also sees the email address of a guest who books. An owner sees the contact details you choose to send with an enquiry.</li>
    <li><strong>Flutterwave</strong> processes online payments and receives your name, email address and the amount.</li>
    <li><strong>Google Firebase</strong> delivers notifications to your phone.</li>
    <li><strong>OpenStreetMap</strong> supplies map images and receives your network address and the area you look at. Your phone's own address lookup service may turn a map position into an address.</li>
    <li><strong>OpenAI</strong> receives the words you type into smart search, with public listing details, to rank the results. It does not receive your name or account.</li>
    <li><strong>Hosting, file storage and email companies</strong> store or send data for us.</li>
    <li><strong>Authorities,</strong> when the law requires it.</li>
</ul>
<p>Some of these companies work outside Uganda, so your data may be handled in other countries.</p>

<h2>How we protect it</h2>
<p>Data travels over encrypted connections. Verification documents are kept in private storage and every time staff open one it is recorded. Administrators need a second code to sign in.</p>

<h2>How long we keep it</h2>
<ul>
    <li>Account data: until you delete your account.</li>
    <li>Verification documents: up to {{ config('marketplace.retention_days') }} days, or until you delete your account.</li>
    <li>Payment, refund and payout records: {{ config('policies.financial_retention_years') }} years, without your name after your account is deleted.</li>
    <li>Quoted content in closed reports: {{ config('policies.closed_report_retention_days') }} days.</li>
    <li>Security logs: {{ config('logging.channels.security.days', 90) }} days.</li>
</ul>

<h2>Your choices</h2>
<ul>
    <li>See and correct your details in your profile.</li>
    <li>Turn location and notifications off in your phone's settings.</li>
    <li><a href="{{ url('/delete-account') }}">Delete your account and data</a>, in the app or on the web.</li>
    @if (config('policies.support_email'))<li>Ask for a copy of your data, or object to how we use it, at <a href="mailto:{{ config('policies.support_email') }}">{{ config('policies.support_email') }}</a>.</li>@endif
    <li>Complain to the Personal Data Protection Office in Uganda.</li>
</ul>

<h2>Children</h2>
<p>DaBroker is for people aged 18 and over. We delete accounts that we learn belong to children.</p>
@endsection
