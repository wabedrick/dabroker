# DaBroker staging and production releases

The first public release uses a separate website and API on one server, without
containers. Its files are in [production](production) and its steps in
[DEPLOYMENT.md](../docs/google-play/DEPLOYMENT.md). `backup.sh` and
`restore-test.sh` serve either setup. The rest of this page describes containers.

Use isolated MySQL, cache, and object storage for each environment. Store runtime
configuration outside the image. Set `APP_ENV` to `staging` or `production`,
`APP_DEBUG=false`, and `APP_URL` to the public HTTPS origin. Set
`SANCTUM_STATEFUL_DOMAINS` to the public hostname, including the port if it is
nonstandard. Use host-only session cookies, `SESSION_SECURE_COOKIE=true`,
`SESSION_HTTP_ONLY=true`, and shared database or Redis sessions. Use a shared
cache for scheduler locks and rate limits. Configure object storage for uploads
and a real queue connection. Set the queue retry interval above 90 seconds.

Push notifications use Firebase Cloud Messaging. Keep the Firebase service
account key on the server only, owned by the container's `www-data` user
(uid 33) and readable by nobody else: `sudo chown 33:33 <key>` and
`sudo chmod 600 <key>`. Point `BROKER_FIREBASE_KEY_FILE` at it and set
`FIREBASE_CREDENTIALS=/run/secrets/firebase-service-account.json` in the API
environment file. Without them, push stays off and the in-app inbox still works.

Build the API image from `backend/api` and the web image from `web_app`.
Supply their immutable tags through `BROKER_API_IMAGE` and `BROKER_WEB_IMAGE`.
Point `BROKER_API_ENV_FILE` at the server-side API environment file. Terminate
TLS at the trusted ingress and forward to the loopback web port. The ingress
must set the forwarded protocol. The web proxy serves the SPA and Laravel API
on the same origin.

```sh
docker compose -f deploy/compose.yml pull
docker compose -f deploy/compose.yml run --rm release
docker compose -f deploy/compose.yml up -d --wait
docker compose -f deploy/compose.yml ps
```

Run the release command once per environment before replacing application
processes. Use backwards-compatible schema changes across rolling releases. To
roll back, select the last healthy image tags and restart the API, workers,
scheduler, and web. Restore a backup into an isolated environment if a schema
change makes that rollback incompatible. Verify database and media recovery
together and record the restored data timestamp.

Before first public traffic, smoke-test browser sign-in, reload, sign-out,
mobile bearer authentication, booking approval, and auction activation and
closure. Confirm that queued delivery survives a worker restart and that
alerts fire for HTTP errors, queue age and failed jobs, and a missing scheduler
heartbeat. Confirm that `/ready` turns unhealthy when a required dependency
fails. Start with a small pilot and establish latency and error budgets from
staging and early production measurements.

For signed Android builds, inject `BROKER_ANDROID_KEYSTORE` (absolute path),
`BROKER_ANDROID_STORE_PASSWORD`, `BROKER_ANDROID_KEY_ALIAS`, and
`BROKER_ANDROID_KEY_PASSWORD` from release secrets before packaging. Debug
builds continue to use Android's debug signing configuration.
