<x-mail::layout>
# {{ $greeting }}

@foreach ($introLines as $line)
{{ $line }}

@endforeach
@if ($actionUrl)
<x-mail::button :url="$actionUrl">
{{ $actionText }}
</x-mail::button>

{{ $actionUrl }}
@endif

{{ config('app.name') }}
</x-mail::layout>
