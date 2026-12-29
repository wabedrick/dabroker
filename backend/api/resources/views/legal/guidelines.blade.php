@extends('legal.layout')
@section('title', 'Community guidelines')
@section('content')
<p class="muted">Version {{ config('policies.version') }}</p>
<p>DaBroker works when people can trust what they see and who they deal with. These rules apply to everything you post: listings, photos, profiles, messages and reviews.</p>

<h2>Be honest</h2>
<ul>
    <li>List only property or accommodation that you own or are allowed to offer, and that is really available.</li>
    <li>Use real, recent photos and correct prices, sizes and locations.</li>
    <li>List each property once.</li>
    <li>Review only people and places you have dealt with. Do not pay for reviews or trade them.</li>
</ul>

<h2>Not allowed</h2>
<ul>
    <li><strong>Fraud and scams:</strong> fake listings, false ownership, or asking for deposits to hold a property that is not yours to offer.</li>
    <li><strong>Harassment and hate:</strong> threats, bullying, sexual advances, or attacks on people because of who they are.</li>
    <li><strong>Discrimination:</strong> refusing people housing because of tribe, race, religion, sex, disability or nationality.</li>
    <li><strong>Sexual or violent content</strong>, and anything that exploits or endangers children. We report child abuse to the authorities.</li>
    <li><strong>Illegal activity,</strong> or offering property for it.</li>
    <li><strong>Spam:</strong> repeated messages, unrelated advertising or misleading links.</li>
    <li><strong>Other people's private details,</strong> such as identity documents, or photos you have no right to use.</li>
</ul>

<h2>Report and block</h2>
<p>You can report any listing, photo, profile, message or review with <strong>Report</strong> in the app. The person is not told who reported them. You can also <strong>block</strong> someone, so that neither of you can message, book with or review the other.</p>

<h2>What happens next</h2>
<p>A member of our team looks at each report. We may hide a listing, remove content, or suspend an account. We tell the person whose content we removed, and we tell you when your report is closed.@if (config('policies.support_email')) If you think we made a mistake, write to <a href="mailto:{{ config('policies.support_email') }}">{{ config('policies.support_email') }}</a>.@endif</p>
<p>If you are in danger or have lost money to a scam, contact the police first.</p>
@endsection
