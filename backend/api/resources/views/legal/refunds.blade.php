@extends('legal.layout')
@section('title', 'Refund policy')
@section('content')
@php($terms = config('bookings.terms'))
@php($period = fn (int $hours) => $hours % 24 === 0 ? ($hours / 24).' '.\Illuminate\Support\Str::plural('day', intdiv($hours, 24)) : $hours.' hours')
<p class="muted">Last updated {{ config('policies.version') }}</p>
@unless (app(\App\Services\FlutterwaveClient::class)->configured())
<p class="card"><strong>Online payment is switched off at the moment.</strong> You pay the host directly, so ask the host about refunds. The rules below apply to stays that were paid through DaBroker.</p>
@endunless
<p>This policy covers accommodation that you pay for online through DaBroker. The rules that apply to you are the ones shown on your booking when the host confirmed it. Later changes do not affect it.</p>

<h2>When you cancel</h2>
<table>
    <tr><th>When</th><th>What you get back</th></tr>
    <tr><td>{{ $period($terms['full_refund_hours']) }} or more before check-in</td><td>Everything, less the fee the payment company charged</td></tr>
    <tr><td>Between {{ $period($terms['partial_refund_hours']) }} and {{ $period($terms['full_refund_hours']) }} before check-in</td><td>{{ $terms['partial_refund_percent'] }}%, less the fee the payment company charged</td></tr>
    <tr><td>Later than that, or you do not arrive</td><td>Nothing</td></tr>
</table>
<p>Check-in time is the one shown on your booking, in Kampala time. To cancel, open the booking in the app or on the website.</p>

<h2>When the host cancels</h2>
<p>You get everything back, with no fee taken off.</p>

<h2>When something is wrong with the stay</h2>
<p>Open your booking and choose <strong>Report a problem</strong> before the host is paid, which is {{ $terms['payout_after_hours'] }} hours after check-in. The host's payment then waits while our team looks at it and decides how much you get back.</p>

<h2>Bookings you have not paid for</h2>
<p>When online payment is available, a confirmed booking shows a time to pay by. If it is not paid by then, it is released and you owe nothing. If money still reaches us after that, we return all of it.</p>

<h2>How refunds are sent</h2>
<p>Our team sends each refund through Flutterwave and records it on your booking, and you get a notification. How long it takes to arrive depends on your bank or mobile money company.@if (config('policies.support_email')) If it has not come, write to <a href="mailto:{{ config('policies.support_email') }}">{{ config('policies.support_email') }}</a> with your booking number.@endif</p>

<h2>What this policy does not cover</h2>
<ul>
    <li>Money you paid a host, owner or seller directly. Ask them, and report the listing if you think it is a scam.</li>
    <li>Buying, renting or bidding on property. Those payments are agreed between the people involved.</li>
</ul>
<p>Nothing here takes away rights that the law gives you.</p>
@endsection
