@php($support = config('policies.support_email'))
@php($pages = app(\App\Services\PolicyPages::class))
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>@yield('title') – DaBroker</title>
    <style>
        :root { --green: #06604d; --ink: #1b1c1a; --muted: #5c5f59; --line: #e4e0d5; }
        * { box-sizing: border-box; }
        body { margin: 0; font: 17px/1.6 system-ui, -apple-system, "Segoe UI", Roboto, sans-serif; background: #fdfcf8; color: var(--ink); }
        header, footer { background: #fff; border-color: var(--line); border-style: solid; border-width: 0; padding: 1rem; }
        header { border-bottom-width: 1px; } footer { border-top-width: 1px; margin-top: 3rem; font-size: .95rem; }
        header div, footer div, main { max-width: 44rem; margin: 0 auto; }
        main { padding: 1.5rem 1rem; }
        .brand { font: 700 1.35rem Georgia, serif; color: var(--green); text-decoration: none; }
        h1 { font: 700 2rem/1.2 Georgia, serif; margin: .5rem 0; } h2 { font-size: 1.25rem; margin: 2rem 0 .5rem; }
        a { color: var(--green); } li { margin: .35rem 0; } .muted { color: var(--muted); }
        nav a { margin-right: 1rem; display: inline-block; padding: .25rem 0; }
        table { border-collapse: collapse; width: 100%; } th, td { text-align: left; vertical-align: top; border-bottom: 1px solid var(--line); padding: .6rem .6rem .6rem 0; }
        .card { background: #fff; border: 1px solid var(--line); border-radius: 14px; padding: 1.25rem; margin: 1.25rem 0; }
        label { display: block; font-weight: 600; margin: .75rem 0 .25rem; } .check { font-weight: 400; display: flex; gap: .6rem; align-items: flex-start; }
        .check input { width: 1.3rem; height: 1.3rem; margin-top: .15rem; flex: none; }
        input[type=email], input[type=text] { width: 100%; font: inherit; padding: .75rem; border: 1px solid #a9aba3; border-radius: 10px; }
        button { font: inherit; font-weight: 600; margin-top: 1rem; padding: .8rem 1.4rem; border: 0; border-radius: 12px; background: var(--green); color: #fff; cursor: pointer; }
        button.danger { background: #a3261b; } button.link { background: none; color: var(--green); padding: .4rem 0; text-decoration: underline; }
        .error { color: #a3261b; font-weight: 600; }
    </style>
</head>
<body>
<header><div><a class="brand" href="{{ url('/support') }}">DaBroker</a></div></header>
<main>
    @if (app()->isLocal() && ! $pages->published())
        <p class="card error" role="note">Draft. This is not published.@if ($pages->missing()) Owner to confirm: {{ implode(', ', $pages->missing()) }}.@endif</p>
    @endif
    <h1>@yield('title')</h1>
    @yield('content')
</main>
<footer><div>
    <nav>
        <a href="{{ url('/terms-and-conditions') }}">Terms</a><a href="{{ url('/community-guidelines') }}">Community guidelines</a>
        <a href="{{ url('/privacy-policy') }}">Privacy</a><a href="{{ url('/delete-account') }}">Delete your account</a>
        <a href="{{ url('/refund-policy') }}">Refunds</a><a href="{{ url('/support') }}">Help</a>
    </nav>
    @if ($support)<p class="muted">Questions? Email <a href="mailto:{{ $support }}">{{ $support }}</a>.</p>@endif
</div></footer>
</body>
</html>
