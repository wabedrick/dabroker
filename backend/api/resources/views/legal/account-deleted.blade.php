@extends('legal.layout')
@section('title', 'Your account was deleted')
@section('content')
<p>Your DaBroker account and the personal details in it have been removed. You are signed out on every device.</p>
<p>Photos and documents are being removed from storage. This normally takes minutes, and at most a few days.</p>
<p>Reference: <strong>{{ $reference }}</strong>. Keep it if you want to ask us about this deletion later.</p>
@endsection
