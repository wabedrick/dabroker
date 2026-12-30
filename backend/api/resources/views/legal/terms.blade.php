@extends('legal.layout')
@section('title', 'Terms and conditions')
@section('content')
<p class="muted">Version {{ config('policies.version') }}</p>
<p>These terms are the agreement between you and {{ config('policies.legal_name') }}, an independent developer who runs DaBroker, when you use the DaBroker app or website. DaBroker is a service name, not a registered company. "We" and "us" mean {{ config('policies.legal_name') }}. By creating an account or posting anything you agree to them and to our <a href="{{ url('/community-guidelines') }}">community guidelines</a>.</p>

<h2>What DaBroker does</h2>
<p>DaBroker is a marketplace. Owners and hosts list property and accommodation, and other people contact them, book or bid. The agreement for a sale, rental or stay is between those people. We are not the owner, seller, landlord or host unless a listing says so.</p>

<h2>Your account</h2>
<ul>
    <li>You must be at least 18 years old.</li>
    <li>Give correct details, keep your password private, and use one account.</li>
    <li>You can <a href="{{ url('/delete-account') }}">delete your account</a> at any time.</li>
</ul>

<h2>What you post</h2>
<ul>
    <li>You remain the owner of what you post. You allow DaBroker to store it and show it to other people in order to run the service.</li>
    <li>You are responsible for it being true, lawful and yours to share.</li>
    <li>We may hide or remove content that breaks these terms or the community guidelines, and suspend the account that posted it.</li>
</ul>

<h2>Checks and verification</h2>
<p>We check some owners, documents and listings. A verified mark says what was checked. It is not a guarantee. Visit the property, check the title with the land registry, and take professional advice before you pay for or sign anything.</p>

<h2>Bookings and payments</h2>
<ul>
    <li>The booking shows the price, the cancellation rules and, when online payment is available, when to pay.</li>
    @if (app(\App\Services\FlutterwaveClient::class)->configured())<li>Online payments are processed by Flutterwave. We pay the host after check-in, and refunds follow our <a href="{{ url('/refund-policy') }}">refund policy</a> and the rules shown on the booking.</li>
    <li>Pay for accommodation only in the ways shown on your booking. We cannot help recover money sent another way.</li>
    @else<li>DaBroker does not take payments at the moment. You agree with the host how and when to pay, and pay the host directly. We never ask you to send us money.</li>
    <li>See the place, or speak to the host, before you pay a deposit. We cannot recover money you pay someone directly.</li>@endif
</ul>

<h2>Auctions</h2>
<p>Only people with a checked identity can bid. A bid is a serious offer to buy at that price. The sale itself is completed between the buyer and the seller under the law that applies to the property.</p>

<h2>Our responsibility</h2>
<p>We work to keep DaBroker available and accurate, but we cannot promise that it will never fail or that every listing is correct. Nothing in these terms takes away rights that the law gives you.</p>

<h2>Changes and law</h2>
<p>If we change these terms in a way that matters, we ask you to agree again before you next post. The laws of Uganda apply.</p>
@endsection
