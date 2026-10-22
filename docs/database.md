# Database

Schema reference and model rules. Source of truth: `db/schema.rb` (PostgreSQL). Money is in **integer cents**.

## Domain model

```mermaid
erDiagram
    GAMES ||--o{ PRODUCTS : "by game_name string"
    PRODUCTS ||--o{ VARIANTS : ""
    VARIANTS ||--o{ SERIALS : "destroy"
    ORDER_ITEMS ||--o| SERIALS : "delivered code, nullify"
    PRODUCTS ||--o{ PRODUCT_IMAGES : ""
    GAMES ||--o{ TAGS : "game_id FK, destroy"
    PRODUCTS ||--o{ PRODUCT_TAGS : "destroy"
    TAGS ||--o{ PRODUCT_TAGS : "destroy"
    PRODUCTS ||--o{ LOCALIZED_DESCRIPTIONS : ""
    LANGUAGES ||--o{ LOCALIZED_DESCRIPTIONS : ""
    PRODUCTS ||--o{ ORDER_ITEMS : "nullify"
    VARIANTS ||--o{ ORDER_ITEMS : "nullify"
    ORDERS ||--o{ ORDER_ITEMS : "destroy"
    ORDERS ||--o{ FEEDBACKS : ""
    ORDERS ||--o{ SUPPORT_MESSAGES : ""
    DISCOUNTS ||--o{ ORDERS : "optional"
    USERS ||--o{ ORDERS : "optional, nullify"

    GAMES { string name "unique" }
    GAMES { string official_name }
    PRODUCTS { string game_name "string, not FK" }
    PRODUCTS { string title }
    PRODUCTS { text description }
    PRODUCTS { string visibility "live | hidden" }
    PRODUCTS { integer priority }
    PRODUCTS { string tier "common | rare | epic" }
    PRODUCTS { string payment_type "single_payment" }
    PRODUCTS { string deliverables "static | serial" }
    TAGS { string name "unique per game" }
    VARIANTS { string title }
    VARIANTS { integer price "cents" }
    VARIANTS { integer stock }
    SERIALS { text code "repeats allowed" }
    SERIALS { boolean available "default true, false once sold" }
    ORDERS { string public_id "20 chars, unique" }
    ORDERS { string email }
    ORDERS { string discord }
    ORDERS { string status "pending|paid|processing|delivered|cancelled|refunded" }
    ORDERS { string stripe_session_id "unique" }
    ORDERS { integer discount_percentage }
    ORDER_ITEMS { integer price "snapshot, cents" }
    ORDER_ITEMS { integer quantity }
    DISCOUNTS { string code "unique" }
    DISCOUNTS { integer percentage }
    DISCOUNTS { integer amount }
    DISCOUNTS { integer remaining }
    DISCOUNTS { string game_name "locks code to one game" }
    DISCOUNTS { datetime expires_at "default +3 months" }
    FEEDBACKS { integer rating "1..5" }
    SUPPORT_MESSAGES { string status "open default" }
    USERS { boolean admin "default false" }
    LOCALIZED_DESCRIPTIONS { text description }
```

> The dashed `GAMES ||--o{ PRODUCTS` relationship is **conceptual** — it's implemented as the `game_name` string column, not an FK.

## Key tables

### `orders`
- `status` default `"pending"`; allowed values validated in `Order`: `pending, paid, processing, delivered, cancelled, refunded`.
- `public_id` — generated in `before_validation` via `SecureRandom.alphanumeric(20).upcase`; unique; used in customer-facing URLs (cancel link, feedback form). The `id` is the internal Stripe `client_reference_id`.
- `stripe_session_id` — unique; the webhook matches on it.
- `discount_id` + `discount_percentage` — snapshot of the discount applied at checkout.
- `user_id` — optional; storefront is userless so usually `NULL`.

### `order_items`
- **Price is a snapshot** of the (discounted) variant price at purchase time — `price` is not derived from the variant later. Changing `variants.price` does not affect past orders.
- `quantity` is always `1` by current design.

### `products` / `variants`
- `products.visibility`: `"live"` (shown on storefront) or `"hidden"` (admin only). Toggled via `ProductsController#product_visibility`.
- `products.priority` — storefront sort order (asc).
- `products.tier` — `"common"` (default), `"rare"` or `"epic"` (`Product::TIERS`, validated). Shown as the RarityBadge on storefront cards and the product banner; every card has the gold BUY button; `/:game/products?tier=` filters by it (the chips filter client-side via `tier_filter_controller.js`, the param is the no-JS fallback). Replaced the old `hot` boolean (migration `20261016130000` moved `hot: true` → `epic`).
- `variants.price` (cents) + `variants.stock`; stock is decremented in the Stripe webhook on payment.
- `products.deliverables` — `"static"` (default; same delivery for every buyer) or `"serial"` (`Product::DELIVERABLES`, validated). Migration `20261022120001` changed the old `"static_value"` default and normalized every non-serial row to `"static"`.
- `serials` (`variant_id` FK, `code` text — not unique, the same code may be added several times, `available` boolean default true, `order_item_id` nullable FK) — for `serial` products each **available** serial is one unit of stock: `Product` syncs each variant's `stock` to its available serial count before validation. Added in the product editor (one code per line, repeats allowed; the editor lists available ones only). On payment the webhook claims the oldest available serial (`Variant#claim_serial!`): it becomes `available: false` and is linked to the order item — sold codes are kept, never deleted.

### `games`
- `name` — URL slug and the value stored in `products.game_name` / `discounts.game_name`; validated lowercase `[a-z0-9-]`, unique. Renaming it rewrites those columns (`Game#rename_game_references`). A game with products can't be destroyed.
- `official_name` — display name (required).
- `image` — Active Storage attachment (`has_one_attached`, preprocessed webp `:thumb` 600px + `:tile` 1200px variants, metadata stripped, served as a srcset). Managed from `/dashboard/games`; falls back to `app/assets/images/<name>.jpg`.

### `tags` / `product_tags`
- `tags` — per-game labels (e.g. "14,000 stones", "144 Z-medals", "10 LRs"). `game_id` is a real FK (unlike `products.game_name`); `name` unique per game (unique index on `[game_id, name]`, case-insensitive check in the model). Created/deleted from the Tags card on the products dashboard.
- `product_tags` — join table (`product_id`, `tag_id`, unique together). Set via `tag_ids` checkboxes in the product editor, which only offers the product's game's tags; changing a product's game drops tags from the old game. **Not rendered on the storefront yet.**

### `discounts`
- `amount` = number of codes to issue; `remaining` = still-redeemable count. `DiscountsController#create` sets `remaining = amount`.
- `percentage` is the discount percent (e.g. `10` = 10% off). **Not validated** (defaults 0).
- `game_name` locks a code to a single game (matches `products.game_name`); blank means the code works on any game (legacy/admin codes). See `valid_for_game?`.
- `expires_at` is the end date. A `before_validation` callback defaults it to **3 months from creation**, so purchase-generated codes last three months. `expired?` is true once `expires_at <= Time.current`.
- `available?` is true only while `remaining.positive?` **and** not expired; `redeem!` atomically decrements `remaining` (`UPDATE … WHERE remaining > 0`) and returns `false` if expired or none left — it runs at checkout; `release!` gives a use back (capped at `amount`) when a pending order is destroyed.

### `users`
- Devise fields only + `admin` boolean (default `false`). No confirmable/lockable/trackable modules.

### `ahoy_visits` / `ahoy_events`
- Standard Ahoy schema. `Ahoy::Visit` geocodes IP on create (skips blank/`127.0.0.1`/`::1`) and writes country/city/region/lat/long.

## Tables with no app code (legacy)

`cart_items` and `wish_lists` exist in the schema but have **no models, controllers, or views** anywhere in `app/`. The README mentions cart/wishlist features, but they are not implemented. Treat them as dead schema — don't assume any cart/wishlist behavior exists. (The only trace is a commented-out line in `product_view_controller.js`.)

## Multi-DB (production)

Production uses **four** Postgres connections from `DATABASE_URL`:
- `primary` — app data
- `cache` — Solid Cache (`db/cache_schema.rb`)
- `queue` — Solid Queue (`db/queue_schema.rb`)
- `cable` — Solid Cable (`db/cable_schema.rb`)

Development/test use the same DB for everything. `bin/docker-entrypoint` loads the `cache`/`queue`/`cable` schemas on boot (errors ignored).

## Migrations & indexes

Indexes worth knowing:
- `orders.public_id` (unique), `orders.stripe_session_id` (unique), `orders.status`, `orders.created_at`
- `discounts.code` (unique)
- `products.game_name`, `products.visibility`, `products.priority`
- `localized_descriptions` unique on `(product_id, language_id)`
- `feedbacks.order_id`, `support_messages.order_id`, `ahoy_*` standard indexes

Run migrations with `bin/rails db:migrate`. Schema is regenerated to `db/schema.rb` automatically; commit it.
