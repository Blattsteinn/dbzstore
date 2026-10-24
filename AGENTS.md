# AGENTS.md — dbzstore ("Account Rift")

Project orientation for AI agents, future-self, and anyone joining the codebase.
This file is the **map** — read it before opening files. Deep dives live in [`docs/`](docs/README.md) and are linked inline below.

## What this is

A **userless e-commerce storefront** for game accounts/items, built with Ruby on Rails 8.1. Customers buy instantly (no account needed), pay via **Stripe Checkout**, and the shop owner fulfills orders from an **admin dashboard**. Email is sent via Resend. Analytics via Ahoy + MaxMind geolocation.

- Rails module: `AccountRift` (see `config/application.rb`)
- Rails `8.1.2`, Ruby `3.3.6`, PostgreSQL, Hotwire (Turbo + Stimulus) with importmap
- Puma + Solid Queue/Cache/Cable (all backed by Postgres in production)
- Deploy: Docker (`Dockerfile`, `bin/docker-entrypoint`) on Railway (Kamal config also present); Puma behind **Thruster** (`bin/thrust`); production host `accountrift.com`. Railway perf checklist (private `DATABASE_URL`, same region, no app sleeping, `SOLID_QUEUE_IN_PUMA`) in [`docs/deployment.md`](docs/deployment.md#railway-performance-checklist)

## Commands (run these)

```bash
bin/setup                # bundle install + db:prepare (+ --reset, --skip-server)
bin/dev                  # run the Rails server (port 3000)
bin/rails server         # same, explicit

bin/rails test           # run the test suite
bin/rails test test/controllers/orders_controller_test.rb   # single file
bin/ci                   # full pipeline: bundler-audit → importmap audit → brakeman → test → db:seed:replant

bin/brakeman             # security scan
bin/bundler-audit        # gem vulnerabilities
bin/rails db:prepare     # create/migrate
bin/rails db:seed        # seed data
bin/rails routes         # dump routes
```

`bin/ci` steps are defined in `config/ci.rb`. On Docker start, `bin/docker-entrypoint` runs `db:prepare` automatically.

> **Workflow**: The user runs the test suite themselves (`bin/rails test`). **Do NOT run tests automatically** after every change/commit, and don't kick off test runs as part of finishing a task unless the user explicitly asks.

## Environment variables

There is **no `.env.example` committed** — see [`docs/setup.md`](docs/setup.md#environment-variables) for the full list. Critical ones:

| Var | Used by |
|---|---|
| `STRIPE_SECRET_KEY` | `config/initializers/stripe.rb` |
| `STRIPE_WEBHOOK_SECRET` | `StripeWebhooksController` (signature verification) |
| `RESEND_API_KEY` | `config/initializers/resend.rb` |
| `CLOUDFLARE_ACCOUNT_ID`, `CLOUDFLARE_ACCESS_KEY_ID`, `CLOUDFLARE_SECRET_ACCESS_KEY`, `CLOUDFLARE_BUCKET` | `config/storage.yml` (R2/S3 production storage) |
| `DATABASE_URL` | `config/database.yml` (production only) |
| `RAILS_MASTER_KEY` | Kamal/Docker secrets |

`dotenv-rails` is loaded in dev/test, so a local `.env` works there.

## Architecture at a glance

```
Storefront (userless)          Admin (Devise + admin flag)
  Games / Products / Variants    DashboardController (products, orders,
  Instant checkout via Stripe       feedback, faqs, discounts, visitors)
  Feedback / Support messages    Product/Discount/Faq/Feedback/SupportMessage CRUD
                                 StripeWebhooksController (payment confirmation)
```

- **No cart, no wishlist, no user checkout.** The storefront is intentionally userless (no `authenticate_user!` anywhere; only admin actions use `authenticate_admin!`). The never-built `cart_items` / `wish_lists` tables were dropped 2026-10-24.
- Products are scoped to games by a **`game_name` string column** (not an FK). Routing pattern: `/:game/products` → e.g. `/dokkan/products`.
- **Money is stored in cents (integer)**. Stripe `unit_amount` = the stored integer. Views convert via `convert_from_cents` helper.

## File map — read this instead of opening files

### Models (`app/models/`)

| File | Contents |
|---|---|
| `product.rb` | `has_many` images/variants (**ordered by id**, so the editor keeps them stable)/order_items/localized_descriptions; scopes `visible` (`visibility: "live"`) / `for_game(name)` / `by_priority`; `live?`; **`units_sold`** (quantity over `Order::PURCHASED_STATUSES`, editor side column); **`duplicate!`** (one save: copies variants/descriptions/tags, appends " Copy"; serials and images are **not** copied, so a serial copy's variants start at stock 0); **`Product.reorder!(priorities)`** (Reorder mode: `{id => priority}`, one query + transaction, returns how many changed); `primary_image`, `thumbnail` (600×600 webp); **`tier`** (`TIERS` = common/rare/epic, default common, validated) → RarityBadge on storefront cards + product banner (BUY is gold on every card; admin sets it with the *Tier* select in the product form; replaced the old `hot` boolean); **`deliverables`** (`DELIVERABLES` = static/serial, validated, default `static`; `serial?`) — chosen in the new/edit forms; for `serial` products a `before_validation` sets every variant's `stock` to its serial count; nested attrs for images/variants/localized descriptions; **`tags` through `product_tags`** (`tag_ids` assigned from the editor; `available_tags` = tags of the product's game; changing `game_name` drops tags from the old game) |
| `tag.rb` / `product_tag.rb` | **Per-game tags** ("14,000 stones", "10 LRs"): `Tag` belongs_to `game` (real FK, unlike products), `name` unique per game (case-insensitive), `for_game_name` scope. `ProductTag` is the join (unique product+tag, touches product). Managed in the products dashboard, attached in the product editor; **shown on the storefront as StatChips** (cards show up to 3, product banner shows all; stone tags first — see `ProductsHelper#stat_chip`) |
| `variant.rb` | belongs_to product; price (cents) + stock; no price validation beyond **`price_euros=`** (editor input in euros — "89.99", "1,284.50", "5,99" → cents; unparseable input adds a price error; blank clears); `has_many :serials` (nested attrs + **`new_serial_codes=`** bulk add, one code per line, skips blank lines; repeated codes are allowed, each is one unit); `available_serials` / `live_serials_count` (stock of a serial variant); **`claim_serial!(order_item)`** (row-locks the oldest `available` serial, sets `available: false` + `order_item`, resyncs stock; `nil` when none left — call inside a transaction) |
| `serial.rb` | **Unique code = one unit of stock** for a variant of a `serial` product. belongs_to variant + `order_item` (optional — the item it was delivered with); `code` (text, stripped; **not unique** — the same code can be added several times, unique index dropped 2026-10-22); **`available`** (default true; false once sold — sold codes are kept, never deleted); scopes `available`, `oldest_first`. **`NO_CODE_TEST` = `"NOCODE"`**: a test code — claimed like any serial, but the webhook then treats the order as "no code left" (without-code customer email + `ToSelfMailer#missing_serial`). The product editor lists available serials only; the admin order page shows the delivered code |
| `game.rb` | `name` (URL slug, unique, lowercase `[a-z0-9-]`) + `official_name` (required); **`has_one_attached :image`** (preprocessed webp `:thumb` 600 + `:tile` 1200 variants, metadata stripped, PNG/JPEG/WebP/GIF only); `has_many :tags` (dependent destroy); `products` (by `game_name`); renaming `name` rewrites `products.game_name` + `discounts.game_name`; `before_destroy` aborts while the game has products |
| `order.rb` | statuses `pending paid processing delivered cancelled refunded`; `before_validation :generate_public_id` (20-char upcased alphanumeric); `paid?`; **`PURCHASED_STATUSES`** = paid/processing/delivered + `purchased?` (dashboard `SOLD_STATUSES` points at it); **`after_destroy` gives the discount use back** while the order is still `pending`; **`fulfill!`** (webhook payment step: stock / serial claim, `paid`, thank-you code — see `stripe_webhooks_controller.rb`); **`close_stripe_session`** (expires the Stripe Checkout session → `:closed` / `:paid` if already complete / `:unknown` if Stripe is unreachable; used by `cancel_stripe_checkout`); belongs_to user/discount (optional) |
| `order_item.rb` | belongs_to order/product/variant; stores `price` at purchase time (snapshot); `has_one :serial` (the delivered code, serial products; nullified on destroy) |
| `discount.rb` | `available?` (has `remaining` **and** not expired), `expired?`, **`valid_for_game?`**, **`redeem!`** (atomic `remaining > 0` decrement — `false` if expired or none left), **`Discount.redeem_code(code, game)`** (find + `valid_for_game?` + `redeem!`; the discount or `nil` — called at checkout), **`release!`** (gives a use back, capped at `amount`); `before_validation` defaults `expires_at` to 3 months from creation; `create` sets `remaining = amount`; `percentage` validated 0..`MAX_PERCENTAGE` (90). `game_name` locks a code to one game (blank = any game) |
| `feedback.rb` | one per order (uniqueness on order); rating 1..5; **on create the order must be `purchased?`** (no reviews on pending/unpaid orders) |
| `support_message.rb` | belongs_to order; status `open` default |
| `faq.rb` | plain question/answer |
| `user.rb` | Devise (`database_authenticatable`, `recoverable`, `rememberable`, `validatable`); admin is a **plain boolean column** |
| `product_image.rb` | `has_one_attached :image`; `IMAGE_TYPES` (PNG/JPEG/WebP/GIF, validated on upload); webp variants `thumbnail` 600/q75, `display` 1200/q80, `hero` 1600/q80, all `strip: true` (no EXIF/ICC); `stored_image?` (false for an unsaved upload — use it before rendering a preview) |
| `language.rb` / `localized_description.rb` | per-language product descriptions (unique per product+language) |
| `ahoy/visit.rb` | geocodes IP on create (GeoIP2 via Geocoder) — sets country/city/region/lat/long |
| `ahoy/event.rb` | standard Ahoy event |
| `concerns/` | **empty** (only `.keep`) |

### Controllers (`app/controllers/`)

| File | Key behavior |
|---|---|
| `application_controller.rb` | `include Pagy::Method`; `authenticate_admin!` (sign-in + `admin?`, else redirect root with "You must be an admin"); **`honeypot_check`** — if `params[:contact_me_by_fax_only]` present, `head :ok` and short-circuit (spam trap) |
| `products_controller.rb` | Thin — logic lives in `Product`. `index` (`Product.visible.for_game(@game.name).by_priority`, includes tags; optional **`?tier=`** filter (`@tier`, unknown values ignored) with `@tier_counts` for the filter chips — the view renders **all** `@all_products` and marks off-tier cards `hidden`, so `tier_filter_controller.js` filters without a reload (links are the no-JS fallback); tracks `"Viewed products"` Ahoy event) / `show` (preloads `localized_descriptions: :language`; found through `visible.for_game`, so a hidden product or another game's URL is a **404** (2026-10-24); tracks `"Viewed product"` event with `product`/`title`/`game` properties) / admin CRUD (`resources :products, except: [:index, :show]` — there is no game-less `/products` URL) + `duplicate` (`POST products/:id/duplicate`, `Product#duplicate!`) + `update_priorities` (`Product.reorder!`). Visibility is set only by the editor's select (the unused `product_visibility` toggle was removed 2026-10-24). `create` redirects into the editor. The editor (admin shell, breadcrumb, sticky save bar with "Unsaved changes") has a **Delivery** select and, while it's `serial`, a per-variant **Codes** list (trash/Undo per code + paste textarea; stock shown as text) — static variants get a stock input; **prices are entered in euros** (`Variant#price_euros`); a **Tags** section (toggle chips; a warning shows only once the game select changes); a side column with store preview, per-variant stock (low ≤ 3) and units sold (`@sold_count`). Priority is no longer in the editor — set it with Reorder mode. In the products list the whole row opens the editor; the ⋯ menu has Edit / Duplicate / View in store / Delete (confirm dialog); the editor's Danger zone also deletes. **No HTTP caching** — `stale?`/`fresh_when` conditional GETs were removed 2026-08-23 so stock changes (variant `decrement!`) and template edits always re-render (etags keyed on product `updated_at` don't cover variant stock or template digests in Rails 8). |
| `orders_controller.rb` | **Checkout endpoint.** `create`: honeypot → **`before_action :load_checkout`** (validates email/variant/quantity, sets `@variant`/`@product`/`@email`/`@discord`/`@quantity`; a redirect halts `create`) → `Discount.redeem_code(code, game_name)` (the `Discount`, or `nil` for unknown, exhausted, expired, or wrong-game codes) → `Order.create!` (pending) → `OrderItem` with discounted price → build Stripe Checkout Session → redirect to Stripe. `cancel_stripe_checkout` (GET `orders/:public_id/cancel`) **first expires the Stripe session** (`Stripe::Checkout::Session.expire`; if it's already complete → keep the order, redirect to instructions; Stripe unreachable → keep the order), then `order.destroy_if_pending`. Admin `update` (status) / `destroy`. See [`docs/flows.md`](docs/flows.md#checkout-flow) |
| `stripe_webhooks_controller.rb` | `POST /stripe/webhooks`, CSRF skipped, **no auth**, signature-verified. `create` verifies the event (`verified_event`) and dispatches to `checkout_completed` / `checkout_expired`; every handled event answers `200 OK`. `checkout.session.completed` → **`order.fulfill!`** (`Order`: `with_lock`, **only if still `pending`** (duplicate/late events for paid/processing/delivered/refunded orders are no-ops) → decrement stock with ≥ 0 guard (serial products instead claim the oldest available serial), `status: paid`, creates the thank-you `Discount` **locked to the purchased game** (`game_name`, `expires_at` = 3 months); returns `[discount, serial, deliverables]` (`"static"`/`"serial"`), discount `nil` for a duplicate) → `send_purchase_emails` (`deliver_later`); no matching order → `report_unmatched_payment`. No discount redemption here (taken at checkout). `checkout.session.expired` → destroy pending order (which releases its discount use). See [`docs/flows.md`](docs/flows.md#stripe-webhook) |
| `dashboard_controller.rb` | `authenticate_admin!` everywhere. `index` (overview: **`?period=` 7d (default, `STATS_WINDOW`) / 30d / 12m** via `PERIODS` — revenue/orders/visitors/views for the window + previous-period deltas + sparklines (`overview_stats`, computed on every load — no caching, removed 2026-10-22), *Latest orders* (falls back to the most recent when the window is empty) and a **Needs attention** card (`load_attention`: pending orders, live variants at stock ≤ `DashboardHelper::LOW_STOCK` = 3, multi-use codes used up or expiring within 7 days)), `products_index` (`game_name` filter, **defaults to `dokkan`** unless the param is present; `?game_name=` shows all games; `?q=` title search + `?visibility=` (both instant, auto-submit); **`?tab=tags`** is the Tags tab — tags for the game with usage count, add form, delete; **`?reorder=1`** is Reorder mode — drag/arrow-key list posting `priorities[id]` to `update_priorities`), `orders_index` (status segments with per-status counts via `ORDER_STATUSES` + any `LEGACY_STATUSES` still in use, `status` as string or array; `?q=` searches e-mail / public ID / discord handle), `order_show`, `feedback_index/show`, `faq_index`, `games_index` (`/dashboard/games`: image, name, slug, product count, Edit / Delete-if-empty), `analytics` (**single merged page with switchable `section` tabs** — `traffic` (default) / `sales` / `product_views`, via the `SECTIONS` constant; only the active section's data is loaded. The default date range is Today for traffic and the last 7 days for Sales/Product Views; selected ranges can be shared across tabs. All tabs have Today/Week/Month/Year quick-range chips — *traffic*: `hour`/`day`/`week` granularity capped at `MAX_BUCKETS`, unique-visitors-only inline-SVG chart with per-bucket hover details, unique-visitor stat with previous-period comparison, referrer/browser/device/OS/country breakdowns and a Pagy 20 visit log; *product views*: top-10 most-viewed + a Pagy 25 `"Viewed product"` event log, products resolved in one query; *sales*: selected-range per-product sold count/revenue and a daily-by-default revenue chart with per-bucket sales/revenue hover details, using `SOLD_STATUSES` = paid/processing/delivered and left-joining products so deleted products still count), `visitors` + `product_views` (**legacy URLs that redirect to `analytics`**, preserving query params), `discount_index` |
| `discounts_controller.rb` | Admin CRUD + public **`check_discount`** JSON endpoint (`{valid:, percentage:}` — does NOT decrement; accepts `code` + `game` and rejects codes locked to another game). `create` sets `remaining = amount`; admin form accepts `game_name`/`expires_at`. `check_discount` is rate-limited 50/hr/IP (see [`docs/security.md`](docs/security.md#rate-limiting-rackattack)) |
| `feedbacks_controller.rb` | Public `index` (Pagy 10, ordered `created_at: :desc`) + `new/create` keyed by **order `public_id`**; admin `edit/update/destroy` |
| `support_messages_controller.rb` | Public `new/create` (keyed by order `public_id` — **required**: `belongs_to :order`, so a blank/unknown ID fails with "Order must exist"); a successful create sets `flash[:support_message_sent]` and redirects to `new`, which reads + deletes that key (so the layout flash stack never prints it) and renders the SupportPage "Message sent" state instead of the form; admin `index/show/update(status)/destroy` (destroy has no redirect) |
| `faqs_controller.rb` | Public `index`; admin CRUD (admin index is actually served by dashboard) |
| `tags_controller.rb` | Admin-only `create` / `destroy` (`resources :tags, only: [:create, :destroy]`); both redirect to the Tags tab, `dashboard_products_path(game_name:, tab: "tags")`, with `:notice`/`:alert` flash |
| `games_controller.rb` | Public `index` (served at **`/`**, the home page; games by `created_at` with images + `@product_counts` = live products per `game_name`, for the roster/tiles; no `fresh_when` since 2026-08-23) / admin `new/create/edit/update/destroy` (dashboard-styled form `games/_form` with image upload + *Remove image*; all redirect to `dashboard_games_path`; destroy refused with `:alert` while products exist) |
| `instructions_controller.rb` | Action named `instructions` (not `index`) — the Delivery page (DeliveryPage design; also Stripe's `success_url`). Renders **one language per request** from `?locale=` (`LANGUAGES` = en/de/fr/it/es, unknown → en) inside `I18n.with_locale` in the view, so the layout stays English; copy lives in `config/locales/delivery.yml` (`delivery.*`, `_html` keys hold `<b>`/`<i>`). The language picker is a `<details>` menu of `?locale=` links (no JS) |
| `legal_controller.rb` | `terms` (`GET /tos`, `tos_path`) / `privacy` (`GET /privacy`, `privacy_path`) — both render the one LegalPage template `legal/show` (Terms/Privacy switch, title, `UPDATED_ON` date, contents box, numbered sections). The document text lives in `legal/_terms` / `legal/_privacy` as `legal_section "Title" do … end` blocks (`LegalHelper`; section numbers, anchors and the contents list are generated) plus an optional `content_for :legal_intro`. Bump `UPDATED_ON` when the text changes. Replaced `TosController`/`PrivacyController` 2026-10-16 |
| `concerns/` | **empty** (only `.keep`) |

### Helpers, Mailers, Jobs

- `app/helpers/products_helper.rb` — storefront rendering: `MARKDOWN_RENDERER` (Redcarpet, sanitized, autolinks, tables), `convert_from_cents(cents)` (float, used for `data-price`), **`euro(cents)`** (`"€39.99"`, plain-text format), **`split_euro(cents)`** (PriceConcepts "B" markup — big euros + small raised `.ev-cur` €/`.ev-ct` cents inside an `.ev-amount`; used on product cards and the variant picker, mirrored by `discount_controller.js#splitEuro`), `markdown(text)`, `demote_headings` (h1→h2… — fixed 2026-10-16, it used to emit `<hh2>`), **`spec_sheet(html)`** (marks bold-only paragraphs `.md-h`), `rarity_badge(tier)`, `stat_tags(product, limit:)`, `stat_chip(tag)`, `sold_out?(product)`.
- `app/helpers/application_helper.rb` — `navigation_games`, `nav_active?`, `game_image_path(game, variant = :tile)` (uploaded image's `:thumb`/`:tile` variant, else legacy `app/assets/images/<name>.jpg`, else nil → placeholder), `game_image_tag(game, sizes:, **opts)` (600w/1200w srcset for uploads; nil when no art).
- `app/helpers/dashboard_helper.rb` — the admin's view kit (Account Rift Admin design system): `ar_icon` (16px outline icons, `ICONS`), `ar_money` (**the one admin currency format, `€1,284.50`**) / `ar_money_range`, `ar_datetime` (`30 Sep 2026, 06:15`) / `ar_date` / `ar_ago`, `ar_game_name`, sidebar `admin_nav_counts` (**one SQL query** for all badge counts) / `admin_nav_link` / `admin_section`, `ar_status_badge`, `ar_discount_state`, `ar_usage`, `ar_row_menu` + `ar_menu_delete` (⋯ menu, delete through the confirm dialog), `ar_pager` ("Showing 1–25 of 54" footer for Pagy), `ar_remove_toggle` (trash/undo for nested `_destroy`), `ar_delta` / `ar_sparkline`, `nice_axis`, `visitors_chart` / `sales_chart` (inline SVG, round y-axis, hover targets keep `data-chart-tooltip`), `breakdown_card` (ranked `ar-bars`, SVG bar widths). `legal_helper.rb` holds `legal_section` (see `legal_controller.rb`). The empty generator stubs were deleted 2026-10-23 — Rails needs no helper file per controller.
- `app/mailers/` — `ApplicationMailer` (from `noreply@accountrift.com`); **`PurchaseSuccessMailerStatic#successful_purchase(order, discount)`** (static products; to customer, "Order {public_id} delivery"; thank-you code, its 3-month expiry, the game it's locked to, and the account-linking instructions; was `PurchaseSuccessMailer` until 2026-10-22); **`PurchaseSuccessMailerSerial#successful_purchase(order, discount, serial)`** (serial products; same subject; the code in a box — or "sent manually shortly" when `serial` is nil — plus summary, thank-you code and support contacts). Both render the shared partials `purchase_success_mailers/_order_summary` and `_discount` (html + text); `ToSelfMailer#mail_self` (to owner, "Order received, {price} EUR"), `#unmatched_payment`, **`#missing_serial(order)`** ("ACTION NEEDED: no serial left…"). (`UserMailer#welcome_email` was never called and was deleted 2026-10-24.)
- `app/jobs/` — `ApplicationJob`, `ProcessImageVariantsJob` (preprocesses 600/1200/1600 webp variants after upload; backfill via `rake images:backfill_variants`), `GeocodeVisitJob` (async Ahoy visit geocoding), **`PurgeAbandonedOrdersJob`** (hourly: destroys orders still `pending` after 25 h, freeing discount uses), **`PrunePersonalDataJob`** (daily: masks visit IPs older than 30 days via `Ahoy.mask_ip`, clears city/region/lat/long; keeps country) — the retention policy stated on the privacy page. Mailers are sent async from the webhook (`deliver_later`; retries via `config/initializers/mailer_retries.rb` — see Gotchas #3).

### Frontend (`app/javascript/controllers/` — Stimulus, importmap)

Controllers are **lazy-loaded** (`lazyLoadControllersFrom` in `controllers/index.js`; `pin_all_from … preload: false` in `config/importmap.rb`): each is fetched only when its `data-controller` appears, so storefront pages don't download admin JS (2026-10-16, PageSpeed "unused JavaScript"). Explicit `pin "controllers/<x>", preload: true` lines are overridden by `pin_all_from` — only `controllers/index` stays preloaded.

| Controller | Purpose |
|---|---|
| `checkout_form_controller.js` | Purchase form submit → shows `#stripe-loading-overlay`, honors HTML5 validation |
| `discount_controller.js` | Fetches `check_discount?code=&game=` JSON (game from `data-discount-game` on the form), applies `% off` to prices, injects code into form; shows "Checking code…" loading state (spinner) while fetching and locks input/button during the request |
| `variant_picker_controller.js` | Compact variant picker that expands to radio-style options and keeps the selected title/price visible |
| `analytics_chart_controller.js` | Displays per-bucket analytics chart tooltips on hover/focus |
| `product_view_controller.js` | Image carousel + lightbox (Android/system back button closes it via History API + `popstate`; close uses `replaceState`, **not** `history.back()`, to avoid triggering a Turbo Drive page restore), variant selection, quantity +/- capped at stock, EUR price display |
| `language_switcher_controller.js` | Product page language dropdown toggles per-language description divs (the Delivery page uses `?locale=` links instead; its old `language_switcher_instructions_controller.js` was removed 2026-10-16) |
| `insert_variant_controller.js`, `insert_image_controller.js` | Admin product form dynamic rows (clone templates `NEW_RECORD` / `NEW_IMAGE`) |
| `clipboard_controller.js` | Copy-to-clipboard |
| `deliverables_controller.js` | Product editor: while Delivery is `serial`, shows each variant's codes (`serialOnly`) and hides the stock input (`staticOnly`); also applies to variants added from the template |
| `admin_confirm_controller.js` | Admin layout: replaces Turbo's confirm with the `<dialog>` ConfirmDialog (`data-turbo-confirm` = title, submitter's `data-confirm-body` / `data-confirm-button`) |
| `admin_nav_controller.js`, `menu_controller.js` | Admin sidebar below 900px (Menu button); ⋯ row menus (`<details>`, one open, outside click/Escape closes) |
| `auto_submit_controller.js`, `row_link_controller.js` | Admin filters that apply on change (search debounced 350 ms); whole-row click on `tr[data-href]` |
| `remove_row_controller.js`, `dirty_form_controller.js`, `reveal_controller.js`, `sortable_controller.js` | Product editor trash/Undo on nested rows; "Unsaved changes" + leave warning; notice shown only once a field changes (game, slug); Reorder mode drag/arrow keys |
| `tier_filter_controller.js` | Game page tier chips: toggles `hidden` on cards, updates heading/count/active chip and `?tier=` via `replaceState` (no reload) |
| `nav_controller.js` | Site nav (layout `nav.site-nav`): mobile hamburger + games dropdown; closes on outside click/Escape |

### Config (`config/`)

- `routes.rb` — see the quirks in Gotchas #1–2. Key routes: `/:game/products`, `resources :games` (index public; new/create/edit/update/destroy admin), `resources :orders` (only create/destroy/update), `GET orders/:public_id/cancel`, `POST stripe/webhooks`, `dashboard/*` (incl. `dashboard/analytics` → `dashboard_analytics_path`, the merged page; `dashboard/visitors` and `dashboard/product_views` still exist but redirect to it), **root (`/`) renders `games#index` directly** (no redirect — saves a round trip on the landing page; changed 2026-10-16); `GET /games` is a 301 to `/` and `resources :games` has no `:index` (so `games_path` is only the POST create URL — link to `root_path`).
- `initializers/stripe.rb` (Stripe API key + open/read timeouts), `resend.rb`, `ahoy.rb` (JS tracking OFF, geocode OFF — geocoding manual in model; visit IP = Ahoy's default `request.remote_ip`, no override), `geocoder.rb` (GeoIP2 MaxMind DB at `vendor/GeoLite2-Country.mmdb`), `rack_attack.rb` (throttles incl. admin sign-in 5/15min per email + 10/15min per IP and password reset 3/hr per email; IP throttles key on `remote_ip`, not Rack's `req.ip`; see [`docs/security.md`](docs/security.md) and the open-risk list in [`docs/security-vulnerabilities.md`](docs/security-vulnerabilities.md)), `mailer_retries.rb` (retries for async mailer delivery).
- `database.yml` — Postgres; production uses 4 connections (primary/cache/queue/cable) all from `DATABASE_URL`.
- `storage.yml` — disk in dev/test, **Cloudflare R2 (S3-compatible)** in production. `production.rb` sets `active_storage.resolve_model_to_route = :rails_storage_proxy` so image URLs are stable, publicly cacheable proxy URLs (not 302s to expiring presigned R2 URLs).
- `deploy.yml` (Kamal), `recurring.yml` (prod only: hourly SolidQueue cleanup @ :12, `PurgeAbandonedOrdersJob` hourly @ :27, `PrunePersonalDataJob` daily 4am), `queue.yml` (worker `polling_interval: 1`)/`cache.yml`/`cable.yml`, `puma.rb` (solid_queue plugin when `SOLID_QUEUE_IN_PUMA`).

## Key domain flows

Full diagrams + detail in [`docs/flows.md`](docs/flows.md). Short version:

- **Checkout**: form (variant, qty=1, email, optional code, honeypot) → `OrdersController#create` → `Order` (pending) + `OrderItem` (discounted price in cents) → Stripe Checkout Session (EUR, `success_url: instructions_url`, cancel → `cancel_stripe_checkout`, **`expires_at` 30 min**) → redirect to Stripe. A Stripe error shows customers a generic flash (details only in the log).
- **Payment confirmed**: Stripe webhook `checkout.session.completed` → row lock, only while `pending` (static: decrement variant stock with ≥ 0 guard; **serial: `variant.claim_serial!(item)` takes the oldest available code**) → `status: paid` → creates the thank-you code (locked to the purchased game, 3-month expiry) → `PurchaseSuccessMailerStatic` or `PurchaseSuccessMailerSerial` (+ `ToSelfMailer#missing_serial` when no code was left) + `ToSelfMailer#mail_self` (`deliver_later`).
- **Order lifecycle**: `pending → paid → delivered` (admin sets via dashboard) / `refunded`. The admin only offers these four (`DashboardController::ORDER_STATUSES`); `processing` / `cancelled` are still valid on `Order` for older records (`LEGACY_STATUSES`: a tab shows only while such orders exist, and the status select keeps an order’s current legacy value).
- **Discount**: created with `remaining = amount` and `expires_at` (3 months); `game_name` locks it to one game. `check_discount` returns validity + percentage for the current game; a use is **taken atomically when the checkout starts** and given back if that pending order is destroyed (cancel, Stripe expiry, Stripe error).

## Gotchas — read before changing code

1. **`dashboard/productss` typo route is load-bearing.** The URL path is `/dashboard/productss` but the helper `dashboard_products_path` is used in ~10 places. Do not "fix" the path without updating all callers.
2. **`resources :discounts` has no `:index`/`:show` GET routes.** `DiscountsController#destroy` used to redirect to `discounts_path` (GET → 404); fixed 2026-10-22 to `dashboard_discounts_path` (the list is `dashboard#discount_index`).
3. **Mailers are sent async (`deliver_later`) from the Stripe webhook** (changed 2026-08-14 from `deliver_now`). The old code comment *"Can't use deliver_later; smth goes wrong & it never gets sent"* is obsolete — Solid Queue runs in production and `ActionMailer::MailDeliveryJob` has `retry_on` (5 attempts, exponential backoff) via `config/initializers/mailer_retries.rb`, so transient Resend failures retry instead of being lost. Verify delivery still works on the next production deploy.
4. **There is no cart or wishlist.** The schema-only `cart_items` / `wish_lists` tables were dropped 2026-10-24 (`DropCartItemsAndWishLists`); don't assume cart functionality exists.
5. **Money is in cents.** `OrderItem#price`, `Variant#price` are integer cents. Never treat as dollars.
6. **A discount use is taken at checkout, not at payment** (changed 2026-10-16). `Discount.redeem_code` (called from `OrdersController#create`) calls `discount.redeem!` (atomic `UPDATE … WHERE remaining > 0`), so a single-use code can't be spent on several simultaneous checkouts; `Order`'s `after_destroy` calls `discount.release!` while the order is still `pending` (cancel link, `checkout.session.expired`, Stripe error, admin delete). An abandoned checkout holds its use until Stripe expires the session (30 min — `expires_at` set at checkout; `PurgeAbandonedOrdersJob` is the 25 h safety net). The webhook no longer redeems. `check_discount` never decrements; it checks `available?` + `valid_for_game?`; `redeem_code` checks `valid_for_game?` then `redeem!` (which refuses expired/exhausted codes) — exhausted, expired, or wrong-game codes are never applied. The post-purchase thank-you code is locked to the game just bought and expires 3 months later.
7. **Storefront is userless by design.** There is no global `authenticate_user!` (the commented-out line was removed 2026-10-24). Admin is a plain `admin` boolean on `users`.
8. **Order `quantity` is always 1 by design** (comment: *"It sure does add more headache now, but it's easier to keep it that way"*). No race-condition handling by design.
9. **Cancel never deletes a payable order.** `cancel_stripe_checkout` expires the Stripe session before deleting (visiting `cancel_url` alone leaves it payable). Pending orders are only ever deleted through `Order#destroy_if_pending` (row lock + status re-check), shared by the cancel link, the expiry webhook and `PurgeAbandonedOrdersJob`. A `checkout.session.completed` with no matching order emails the owner (`ToSelfMailer#unmatched_payment`) — never silently ignore it. (The old else-branch "missing template" bug is gone; non-pending orders redirect to instructions.)
10. **Honeypot spam trap**: any form posting to orders/feedbacks/support_messages must include hidden field `contact_me_by_fax_only` (rendered off-screen). Presence → `head :ok` short-circuit.
11. **Dead code was cleared 2026-10-23/24** (alternative product designs, unused stylesheets/partials/JS controllers, `UserMailer`, PWA stubs, cart/wishlist tables — see `plans/dead-code-2026-10-23.md`). Don't re-add generator stubs: helpers are off in `config.generators`.
12. **Controller tests now have full coverage** (2026-08-14): all files in `test/controllers/` are real — games/instructions/faqs/support_messages/admin_dashboard scaffolds were replaced, and feedbacks was completed. `fixtures :all` is commented out and most fixtures are empty templates — write tests with inline records (no factories). Known bugs asserted by tests: `SupportMessagesController#destroy` has no redirect (record is destroyed, Rails returns an implicit empty response); `FaqsController#create` was fixed to use `@faq` so the failed-save `new` render works.
14. **Two distinct Ahoy view events**: products `index` tracks `"Viewed products"` (plural) and products `show` tracks `"Viewed product"` (singular, properties `product`/`title`/`game`). The dashboard overview "Product Views" stats and the `/dashboard/analytics` Product views section count the singular event only. Every request records a view (no `stale?` 304 short-circuit since 2026-08-23).
13. **Game scoping is by `game_name` string on products**, not an association. Exception: `tags.game_id` is a real FK to `games`.
14. **Production hosts**: `accountrift.com`, `*.accountrift.com`, `*.up.railway.app` (see `config/environments/production.rb`).
15. **Above-the-fold images are not lazy** (2026-10-16, PageSpeed LCP request discovery): the first 4 product cards on `/:game/products` load eagerly with `fetchpriority="high"` on the first, and the games-page hero roster has no `loading="lazy"`. Keep `lazy` for everything below the fold only.
15. **SEO meta conventions (2026-08-14)**: public views set `content_for(:title)` and `content_for(:meta_description)` (layout falls back to `"Account Rift"` / a default description). Layout has `<html lang="en">` and wraps `yield` in `<main class="site-main">` so the footer sticks to the viewport bottom on short pages (body is a flex column; `.site-main { flex: 1 0 auto }`). Localized product descriptions render through `demote_headings` (products_helper) so product pages keep a single h1 (the product title); the instructions page renders only the selected language, so it has one h1 in that language. `public/sitemap.xml` is **STATIC** — regenerate it when products are added/removed/hidden. `public/llms.txt` and the robots.txt `Sitemap:` line exist; robots.txt disallows `/users`, `/dashboard`, `/orders`, `/stripe`.

16. **Inline `style="…"` attributes are silently blocked by the app CSP** (`content_security_policy.rb` sets `style_src :self, :https` with a nonce, and nonces do not cover style *attributes*). So `style="overflow-x: auto"` wrappers stop scrolling and `style="width: X%"` bars render flat. Use classes (`.table-scroll`, `.card-body--flush`, `.nowrap`, `.row-action`, `.ef-max-100`, …) or SVG presentation attributes instead. `#dashboard-container` uses `grid-template-columns: 248px minmax(0, 1fr)` so wide tables scroll inside their card instead of blowing out the page.
17. **Storefront design system (2026-10-16).** Storefront views follow the "Account Rift" Design System artifact (claude.ai/artifact/2kNSudAnnma64jpji8qmjr). `app/assets/stylesheets/design_system.css` holds the tokens (`--void`, `--surface-100/200`, `--line`, `--ink`/`--ink-soft`/`--ink-muted`, `--ki` cyan, `--stone` gold, `--rarity-common/rare/epic`, spacing/radius/shadow, `--font-display` Orbitron / `--font-sans` Inter) and the `ev-*` components (`ev-btn`, `ev-rarity`, `ev-stat`, `ev-card`, `ev-tile`, `ev-hero--select`/`--hud`, `ev-chip`, `ev-faq`, `ev-pay`, `ev-page`). Admin pages now load only `dashboard.css` (`layouts/admin`), but keep storefront CSS scoped anyway (`ev-` classes, `#games-index-page`, `#product-index-page`, `.hero-purchase-panel …`) — never bare element/generic selectors. Pages: games#index = Storefront, products#index = GamePagePlain, products#show = ProductPage, faqs#index = FAQPage (`<details name="faq">` exclusive accordion), support_messages#new = SupportPage (`#support-page` in `support_messages.css`), instructions#instructions = DeliveryPage (`#delivery-page` in `instructions.css`), legal#terms/privacy (`/tos`, `/privacy`) = LegalPage. Gold (`--stone`) is only for the BUY button and stone counts; cyan (`--ki`) is selection/focus.
18. **CSP nonce is a fresh `SecureRandom.base64(16)` per request** (since 2026-10-16; it used to be `request.session.id`, which was blank on a visitor's first page so that page ran no JS). `script_src` is `:self` only — don't add CDN scripts without listing their host. Turbo Drive is fine with per-request nonces (it blanks `nonce` when diffing `<head>`), but **inline `<script>` tags in the body would be blocked after a Turbo navigation** — keep JS in Stimulus controllers.
19. **Client IP = `request.remote_ip`, with Railway's proxy range `100.64.0.0/10` trusted** (`config/application.rb` `trusted_proxies`). Without it every request looked like it came from `100.64.0.x`. Rack's `req.ip` ignores that setting, so Rack::Attack keys on `ActionDispatch::Request.new(req.env).remote_ip`.

## Conventions

- **Admin design system (2026-10-22).** Admin views follow the "Account Rift Admin" Design System artifact (claude.ai/artifact/SWKQXWtykZ9tK7JkAVz9tG; its `Proposed-changes.md` is the spec). Every action behind `authenticate_admin!` renders in **`layouts/admin`** (`ApplicationController` picks it via `admin_page?`): sidebar shell (Sales / Catalog / Content), no storefront nav, and **only `fonts.css` + `dashboard.css`** (tokens `--canvas`/`--surface*`/`--ink*`/`--accent`/`--status-*` + `ar-*` components). Rules: colour means state or action only (one violet `ar-btn--primary` per view), sentence case, money via `ar_money`, dates via `ar_datetime`, IDs in `ar-mono` without `#`, whole-row click + trailing ⋯ menu, every delete through the confirm dialog (`data-turbo-confirm`), filters apply on change (GET, state in the URL), pagination in the card footer (`ar_pager`), forms built from `ar-section`/`ar-field`/`ar-input`. Form errors: `dashboard/_form_errors`; flash: `dashboard/_flash`.
- **Strong params** use Rails 8 `params.expect(...)` (e.g. `params.expect(order: [:status])`).
- **No linter** — RuboCop is intentionally disabled (the `Style: Ruby` step in `config/ci.rb` and the `lint` job in the GitHub workflow are commented out). Don't uncomment it or run it.
- **Views** live under `app/views/{products,orders,dashboard/{product,order,feedback,faq,discount},...}` (dashboard `index.html.erb` and the merged `analytics.html.erb` sit at the dashboard root).
- **Dashboard** is a single `DashboardController` with many actions, not a separate namespace; the shell (`layouts/admin` + `dashboard/_sidebar`) wraps it and the admin actions of the other controllers.
- **Flash keys** vary (`:successful_edit`, `:fail_edit`, `:alert`, ...) — follow the existing pattern per feature rather than assuming a standard.
- **Emails** use Resend (production) / `letter_opener` (development). Markdown rendering is Redcarpet + sanitize via `products_helper`.

## Testing

`bin/rails test`. See [`docs/testing.md`](docs/testing.md) for details, what's covered, and how to extend.

## Docs index

- [`docs/README.md`](docs/README.md) — index
- [`docs/setup.md`](docs/setup.md) — local setup + all env vars
- [`docs/architecture.md`](docs/architecture.md) — deep-dive on structure & conventions
- [`docs/database.md`](docs/database.md) — schema + model reference
- [`docs/flows.md`](docs/flows.md) — checkout, webhook, order lifecycle, discounts (with diagrams)
- [`docs/admin-guide.md`](docs/admin-guide.md) — how to run the shop (for humans)
- [`docs/security.md`](docs/security.md) — auth, rate limits, spam protection
- [`docs/security-vulnerabilities.md`](docs/security-vulnerabilities.md) — known/likely vulnerabilities, ranked, with fixes
- [`docs/deployment.md`](docs/deployment.md) — Kamal, Docker, production
- [`docs/testing.md`](docs/testing.md) — test conventions

When you change code, keep this map accurate — update the relevant line/file entry in the same change.
