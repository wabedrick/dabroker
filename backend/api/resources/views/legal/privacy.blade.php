@extends('legal.layout')
@section('title', 'Privacy policy')
@section('content')
@php($email = config('policies.support_email'))
@php($payments = app(\App\Services\FlutterwaveClient::class)->configured())
<p class="muted">Last updated {{ config('policies.version') }}</p>
<p>This policy explains what the DaBroker app and website collect, why, who receives it, and what you can do about it.</p>

<h2>Who we are</h2>
<p>DaBroker is run by {{ config('policies.legal_name') }}, an independent developer{{ config('policies.legal_address') ? ', '.config('policies.legal_address') : '' }}. DaBroker is not a registered company. "We" on this page means {{ config('policies.legal_name') }}, who decides how your data is used.@if ($email) Contact us about it at <a href="mailto:{{ $email }}">{{ $email }}</a>.@endif</p>

<h2>What we collect, and why</h2>
<table>
    <tr><th>Data</th><th>Why</th></tr>
    <tr><td><strong>Account:</strong> name, email address, password (stored only in scrambled form), the role you choose, and a phone number and country if you add them</td><td>To run and protect your account</td></tr>
    <tr><td><strong>Profile:</strong> photo and bio, if you add them</td><td>To show other people who they are dealing with</td></tr>
    <tr><td><strong>Listings:</strong> descriptions, prices, address, map position, links, and photos of the property</td><td>To show your property or accommodation. Hidden data in photos, such as where they were taken, is removed.</td></tr>
    <tr><td><strong>Documents:</strong> identity and ownership documents, if you ask to be verified or to bid</td><td>To prevent fraud</td></tr>
    <tr><td><strong>What you do here:</strong> messages, enquiries, reviews, reports, blocked people, saved listings and what you type into search</td><td>To provide those features and look into complaints</td></tr>
    <tr><td><strong>Bookings and payments:</strong> stays, notes to the host, bids, amounts, payment status and references</td><td>To manage stays, auctions, refunds and payouts. @if ($payments) You type card and mobile money details on the payment company's page. We never receive them.@else Online payment is switched off, so we do not take card or mobile money details.@endif</td></tr>
    <tr><td><strong>Payout details:</strong> account name and number, if you host</td><td>To pay you</td></tr>
    <tr><td><strong>Approximate location:</strong> the general area your phone is in, only when you tap to use it and allow it</td><td>To show places near you and open the map in your area. The app does not ask for your exact position and never follows you in the background. You can search by area without allowing it.</td></tr>
    <tr><td><strong>Exact position of a property:</strong> the map pin you place and confirm when you list it</td><td>To show people where the property is. It comes from the pin you place, not from your phone, and is public with the listing.</td></tr>
    <tr><td><strong>Device:</strong> network address, device or browser type, sign-in times, and a notification token</td><td>To keep you signed in, protect accounts and deliver notifications</td></tr>
</table>
<p>Fingerprint or face unlock happens on your phone. We never receive that data. On your phone, the app keeps your sign-in and an encrypted copy of your recent bookings, so that you can open them offline.</p>

<h2>Analytics, diagnostics and adverts</h2>
<p>We do not use analytics or crash-reporting companies, show other companies' adverts, or use advertising identifiers. Our server keeps error and security logs to fix faults and stop attacks. We count how often promoted listings are viewed.</p>

<h2>What other people can see</h2>
<ul>
    <li><strong>Everyone,</strong> signed in or not: your listings with their photos, address and map position, any contact number in the listing, and the name, photo and role shown with your listings and reviews.</li>
    <li><strong>A host</strong> also sees the email address and notes of a guest who books.</li>
    <li><strong>An owner</strong> sees the contact details you choose to send with an enquiry.</li>
    <li><strong>Our staff</strong> see what they need to check listings, handle reports, and send refunds and payouts.</li>
</ul>

<h2>Companies that receive data</h2>
<ul>
    <li><strong>{{ config('policies.service_providers') ?: '[owner to confirm: companies that host the server, store files and send email]' }}</strong>: these companies host our server, store files or send email for us.</li>
    @if ($payments)<li><strong>Flutterwave</strong> processes online payments for stays. It receives your name, email address, the amount and the name of the accommodation.</li>@endif
    <li><strong>Google Firebase</strong> delivers notifications to your phone. It receives the notification and its token.</li>
    <li><strong>OpenStreetMap</strong> supplies map images. It receives your network address and the area you look at. Your phone's own address service, usually Google's, may turn a map position into an address.</li>
    <li><strong>Google Fonts</strong> supplies lettering on our website, not in the app. It receives your network address.</li>
    @if (config('services.openai.api_key'))<li><strong>OpenAI</strong> ranks smart search results. It receives the words you type there and public listing details, not your name or account.</li>@endif
    <li><strong>WhatsApp</strong> opens only if you tap its button. What you send there follows WhatsApp's own policy.</li>
</ul>
<p>We also give data to the authorities when the law requires it. We do not sell personal data. Some of these companies work outside Uganda, so your data may be handled in other countries.</p>

<h2>How we protect it</h2>
<p>Data travels over encrypted connections. Payout details are encrypted in our database. Verification documents are kept in private storage, only authorized staff can open them, and each time is recorded. Administrators need a second code to sign in. No system is perfectly safe, so tell us if you notice something wrong.</p>

<h2>How long we keep it</h2>
<ul>
    <li>Account data, listings and messages: until you delete your account.</li>
    <li>Verification documents: up to {{ config('marketplace.retention_days') }} days, or until you delete your account.</li>
    <li>Booking, payment, refund, payout and bid records: {{ config('policies.financial_retention_years') }} years, without your name after your account is deleted.</li>
    <li>Quoted content in closed reports: {{ config('policies.closed_report_retention_days') }} days.</li>
    <li>Security logs: {{ config('logging.channels.security.days', 90) }} days.</li>
</ul>
<p>Backup copies can still hold deleted data until they are replaced.</p>

<h2>Deleting your account</h2>
<p>You can <a href="{{ url('/delete-account') }}">delete your account and data</a> yourself, in the app or on the web. That page lists what is deleted, what we keep, and when deletion has to wait.</p>

<h2>Your rights</h2>
<ul>
    <li>See and correct your details in your profile.</li>
    <li>Turn location and notifications off in your phone's settings.</li>
    <li>Ask for a copy of your data, ask us to correct or erase it, or object to how we use it.@if ($email) Write to <a href="mailto:{{ $email }}">{{ $email }}</a>.@endif We will check that the account is yours first.</li>
    <li>Complain to the Personal Data Protection Office in Uganda.</li>
</ul>

<h2>Children</h2>
<p>DaBroker is for people aged 18 and over. We delete accounts that we learn belong to children.</p>

<h2>Changes</h2>
<p>We change the date at the top when this policy changes. If a change matters to you, we ask you to agree again before you next post.</p>
@endsection
