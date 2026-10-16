# Deployment

How this app runs in production: Docker image, Kamal deploy, and the production configuration.

## Stack in production

- **Rails 8.1** on Puma (threads from `RAILS_MAX_THREADS`, default 5)
- **PostgreSQL** — one server, **four databases/connections**: `primary`, `cache` (Solid Cache), `queue` (Solid Queue), `cable` (Solid Cable). All from `DATABASE_URL`.
- **Solid Queue** supervisor runs **inside Puma** when `SOLID_QUEUE_IN_PUMA` is set (which Kamal does via `env.clear`). Jobs: `ProcessImageVariantsJob`, `GeocodeVisitJob`, the recurring `PurgeAbandonedOrdersJob` / `PrunePersonalDataJob`, and `deliver_later` mailers.
- **Active Storage** → **Cloudflare R2** (S3-compatible) in production, disk in dev/test. Production uses **proxy mode** (`resolve_model_to_route = :rails_storage_proxy`): image URLs are stable `/rails/active_storage/.../proxy/...` paths with `Cache-Control: public, max-age=1 year`, so browsers, Thruster and Cloudflare (if `accountrift.com` is proxied) cache them, instead of 302s to 5-minute presigned R2 URLs.
- **Email** → Resend (production) / letter_opener (dev).
- **Assets** → served from `/rails/public/assets` (compiled in the image); PWA views present but routes commented out.

## The Docker image (`Dockerfile`)

Multi-stage build:
- Base `ruby:3.3.6`, installs **jemalloc**, **libvips**, **postgresql-client**.
- Uses **Bundler 4.0.4**.
- Precompiles assets with `SECRET_KEY_BASE_DUMMY=1 ./bin/rails assets:precompile` (needs `RAILS_MASTER_KEY` at runtime, not build).
- Runs as non-root user `rails`.
- `ENTRYPOINT ["bin/docker-entrypoint"]` — runs `bin/rails db:prepare` + loads `cache`/`queue`/`cable` schemas on boot.
- `CMD ["./bin/thrust", "./bin/rails", "server", "-b", "0.0.0.0"]` — **Thruster** sits in front of Puma (gzip, in-memory cache of public responses such as proxied images, X-Sendfile). Thruster listens on `HTTP_PORT` and hands Puma `PORT=TARGET_PORT` (3000). The entrypoint sets `HTTP_PORT` from the platform's `PORT` (Railway), falling back to 80 (Kamal), and moves Puma to 3001 if they would collide.

## Kamal (`config/deploy.yml`)

- Service/image name: `account_rift` (`service: account_rift`, `image: account_rift`).
- **Server is a placeholder** (`192.168.0.1`) — update to the real host before first deploy.
- Registry: local `localhost:5555` (update to a real registry for production).
- `env.secret: [RAILS_MASTER_KEY]` — encrypted credentials via the master key.
- `env.clear: SOLID_QUEUE_IN_PUMA: "true"` — queue runs in-process.
- Volume: `account_rift_storage:/rails/storage` (persistent Active Storage).
- `asset_path: /rails/public/assets`, `builder.arch: amd64`.
- Aliases defined: `console`, `shell`, `logs`, `dbc`.

Deploy flow (standard Kamal):

```bash
bin/kamal setup    # first time (provisions server, registry, secrets)
bin/kamal deploy   # build + push image + rollout
bin/kamal console  # rails console on the server
bin/kamal logs     # follow logs
```

## Production environment highlights (`config/environments/production.rb`)

- `default_url_options host: "accountrift.com"` — used for URLs generated in emails (e.g. instructions/cancel links).
- `assume_ssl` + `force_ssl`.
- `config.hosts = ["accountrift.com", /.*\.accountrift\.com/, /.*\.up\.railway\.app/]` — note the Railway host is allowed (legacy of a previous host).
- Active Storage service `:cloudflare` (R2), cache `:solid_cache_store`, queue adapter `:solid_queue` (writes to `queue` DB).
- Mailer `:resend`, `log_level` from `RAILS_LOG_LEVEL` (default `info`).

## Recurring maintenance

`config/recurring.yml` (production only) clears finished Solid Queue jobs hourly at minute 12, purges abandoned pending orders hourly, and applies the visit-data retention policy daily:

```yaml
production:
  clear_solid_queue_finished_jobs:
    command: "SolidQueue::Job.clear_finished_in_batches(sleep_between_batches: 0.3)"
    schedule: every hour at minute 12
  purge_abandoned_orders:
    class: PurgeAbandonedOrdersJob
    schedule: every hour at minute 27
  prune_personal_data:
    class: PrunePersonalDataJob
    schedule: every day at 4am
```

## Production secrets checklist

- `RAILS_MASTER_KEY` (Kamal secret)
- `DATABASE_URL`
- `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`
- `RESEND_API_KEY`
- `CLOUDFLARE_ACCOUNT_ID`, `CLOUDFLARE_ACCESS_KEY_ID`, `CLOUDFLARE_SECRET_ACCESS_KEY`, `CLOUDFLARE_BUCKET`
- `RAILS_MAX_THREADS`, `WEB_CONCURRENCY`, `JOB_CONCURRENCY` as needed
- `SOLID_QUEUE_IN_PUMA=true` — **must be set in Railway variables too**; `config/deploy.yml` is Kamal-only. Without it no jobs run (mailers, geocoding, image variant preprocessing).

## Railway performance checklist

- `DATABASE_URL` should use the **private** network host (`postgres.railway.internal`, via the `${{Postgres.DATABASE_URL}}` reference), not the public `*.proxy.rlwy.net` TCP proxy — the public proxy adds 20–100 ms to every query.
- Keep the app and Postgres in the **same region**, close to customers (EU).
- Keep **App Sleeping off** — a cold start boots Rails four times in `bin/docker-entrypoint`.
- Check `Completed 200 OK in …ms (ActiveRecord: …ms)` in logs: high ActiveRecord time with few queries means network latency, not missing indexes.

## Health check

`GET /up` → `rails/health#show` (Rails 8 built-in). Returns `200` if the app boots, `500` otherwise — used by load balancers/uptime monitors.
