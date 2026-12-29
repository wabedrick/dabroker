@extends('legal.layout')
@section('title', 'This page is being finalised')
@section('content')
<p>We are still checking this page and will publish it soon. You are not asked to agree to anything until then.</p>
<p>You can already <a href="{{ url('/delete-account') }}">delete your account</a> or <a href="{{ url('/support') }}">get help</a>.</p>
@endsection
