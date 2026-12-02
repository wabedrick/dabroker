# DaBroker web app

Run `npm ci` and `npm run dev` from this directory. Start Laravel on
`127.0.0.1:8000`. Vite proxies API and CSRF requests from port 5173.
Include the Vite host and port in Laravel's `SANCTUM_STATEFUL_DOMAINS`.

Run `npm run build` to create the production bundle. Serve the web app and the
Laravel API from the same HTTPS origin. See the [deployment runbook](../deploy/README.md).
