# Flows

The money flows — checkout, payment confirmation, order lifecycle, discounts. These are the parts most worth understanding before touching code.

## Order lifecycle

```mermaid
stateDiagram-v2
    [*] --> pending: order created at checkout
    pending --> paid: Stripe webhook (checkout.session.completed)
    pending --> [*]: cancelled (Stripe expired / user cancels → order destroyed)
    paid --> processing: admin (dashboard)
    processing --> delivered: admin (dashboard)
    paid --> refunded: admin
    processing --> refunded: admin
    delivered --> refunded: admin
    delivered --> [*]
    refunded --> [*]
```

- `pending` → `paid` happens **only via the Stripe webhook** — never in the controller.
- `processing` / `delivered` / `refunded` / `cancelled` are set by the **admin** from the dashboard (`OrdersController#update`, permitted param `:status`).
- `cancelled` is a manual admin state, distinct from a cancelled Stripe session (which destroys the pending order).

## Checkout flow

```mermaid
sequenceDiagram
    participant U as Customer (browser)
    participant P as ProductsController (storefront)
    participant F as Purchase form + checkout-form Stimulus
    participant O as OrdersController#create
    participant S as Stripe
    participant W as StripeWebhooksController

    U->>P: GET /:game/products/:id
    P-->>U: product page (variant, price, form w/ hidden honeypot field)
    U->>F: click "Buy" (variant, qty=1, email, optional code)
    F-->>O: POST /orders (email, variant_id, quantity, code, contact_me_by_fax_only="")
    O->>O: honeypot_check → params[contact_me_by_fax_only] present? → head :ok (STOP)
    O->>O: validate email regex + variant_id + quantity
    O->>O: Discount.redeem_code(code, game_name) → takes one use (discount.redeem!) → discount (nil if not found, exhausted, expired, or wrong game)
    O->>O: Order.create!(status=pending) + OrderItem(price = variant.price × (100−pct)/100, rounded)
    O->>S: Stripe::Checkout::Session.create(mode=payment, eur, line_items, success_url=instructions_url, cancel_url=.../orders/:public_id/cancel)
    O->>O: order.update!(stripe_session_id)
    O-->>U: 302 → Stripe hosted checkout
    U->>S: pay with card
    S-->>W: webhook checkout.session.completed
    W->>W: verify signature (STRIPE_WEBHOOK_SECRET)
    W->>W: order = Order.find_by(stripe_session_id) ; order.with_lock ; skip unless still pending
    W->>W: static: decrement variant stock / serial: claim oldest available serial; order.update!(status: "paid")
    W->>W: create thank-you Discount (locked to purchased game, expires in 3 months)
    W->>W: PurchaseSuccessMailerStatic or PurchaseSuccessMailerSerial + ToSelfMailer (deliver_later)
    U->>S: success → redirect to success_url (instructions page)
```

Key implementation details (`OrdersController#create`):

1. **Honeypot** — `before_action :honeypot_check` fires first. If the hidden `contact_me_by_fax_only` field is filled (bot), respond `head :ok` and do nothing.
2. **Validation** — email must match `URI::MailTo::EMAIL_REGEXP`, `variant_id` + `quantity` present. `quantity` must be exactly `1` (by design).
3. **Discount** — `Discount.redeem_code(code, game_name)` looks up `Discount.find_by(code:)`, checks `valid_for_game?` and takes one use with `redeem!`; it returns the discount, or `nil` when the code is not found, **no longer available** (expired or no uses left), or **locked to a different game**. The order stores `discount_percentage` (0 without a code).
4. **Price** — `OrderItem.price = (variant.price × (100 − percentage) / 100.0).round` (integer cents).
5. **Stripe** — session `mode: "payment"`, currency `eur`, `customer_email`, `client_reference_id: order.id`, `success_url: instructions_url`, `cancel_url: cancel_stripe_checkout_order_url(public_id: order.public_id)`.
6. **Failure** — `rescue Stripe::StripeError` destroys the just-created order and redirects back to the game's products page with the error message.

## Cancel flow

```mermaid
sequenceDiagram
    participant U as Customer
    participant S as Stripe
    participant O as OrdersController#cancel_stripe_checkout
    U->>S: abandon/close Stripe checkout
    S-->>U: cancel_url: GET /orders/:public_id/cancel
    O->>O: find order by public_id
    alt order.status == "pending"
        O->>S: Checkout::Session.expire(stripe_session_id)
        alt expired now, or already expired
            O->>O: order.destroy_if_pending (row lock; frees discount use)
            O-->>U: redirect game products, alert "Payment was cancelled"
        else already complete (paid in another tab)
            O-->>U: redirect instructions_url (webhook marks it paid)
        else Stripe unreachable
            O-->>U: redirect game products, alert "Payment was cancelled"
            Note over O: order kept — paid later → webhook finds it; else expiry webhook deletes it
        end
    else not pending
        O-->>U: redirect instructions_url
    end
```

**Why expire first:** visiting `cancel_url` does not close a Stripe Checkout Session. Without `expire`, a customer could press Back and pay for an order we had already deleted. If a `checkout.session.completed` ever arrives with no matching order anyway, the webhook logs it and emails the owner (`ToSelfMailer#unmatched_payment`: session id, customer email, amount) so it can be refunded or fulfilled by hand.

Stripe also sends `checkout.session.expired` — the webhook destroys pending orders for expired sessions as a safety net (`destroy_if_pending`, so it never races the cancel link into freeing a discount use twice).

## Stripe webhook

`POST /stripe/webhooks` → `StripeWebhooksController#create` (CSRF skipped, no auth). `create` only verifies and dispatches; the steps live in private handlers and `Order#fulfill!`.

1. `verified_event`: read raw body + `HTTP_STRIPE_SIGNATURE` header.
2. `Stripe::Webhook.construct_event(payload, sig, ENV["STRIPE_WEBHOOK_SECRET"])` — returns `400` on `JSON::ParserError` or `Stripe::SignatureVerificationError`.
3. Dispatch on `event.type`:
   - **`checkout.session.completed`** (`checkout_completed`)
     - Find order by `stripe_session_id`; none → `report_unmatched_payment` emails the owner. Then **`order.fulfill!`** — everything below up to the thank-you code runs inside its `with_lock` and **only if the order is still `pending`**, so duplicate or concurrent deliveries — and late events for orders already `processing`/`delivered`/`refunded`/`cancelled` — change nothing (no stock, status, code, or email).
     - For each order item: **static** product → `item.variant.decrement!(:stock, item.quantity)` (only while stock suffices). **Serial** product → `item.variant.claim_serial!(item)`: row-locks the oldest `available` serial, sets `available: false` + `order_item_id`, and sets stock to the remaining available count. No code left → `nil` (logged). A claimed serial with the code **`NOCODE`** (`Serial::NO_CODE_TEST`) is also treated as `nil` — a test code for the no-code path.
     - `order.update!(status: "paid")`.
     - Create the one-time thank-you `Discount` (`amount: 1, remaining: 1, percentage: 20`) **locked to the purchased game** (`game_name`) with `expires_at` defaulting to 3 months out.
     - `send_purchase_emails`: the customer email — `PurchaseSuccessMailerStatic.successful_purchase(order, discount)`, or for serial products `PurchaseSuccessMailerSerial.successful_purchase(order, discount, serial)` (with `serial` nil it says the code follows manually, and `ToSelfMailer.missing_serial(order)` alerts the owner) — plus `ToSelfMailer.mail_self(order)` (owner). All `deliver_later` (retried by `mailer_retries.rb`).
   - **`checkout.session.expired`** (`checkout_expired`)
     - Find order by `stripe_session_id`; if found and still `pending`, destroy it (`Order#after_destroy` gives its discount use back).
4. Respond `200 "OK"` for every verified event (duplicates and unknown sessions included).

> Only `completed` and `expired` are handled. Other event types are acknowledged and ignored.

## Discounts

```mermaid
flowchart LR
    A[Admin creates discount<br/>remaining = amount<br/>game_name + expires_at] --> B[check_discount endpoint<br/>valid + percentage, no decrement]
    C[Customer enters code at checkout] --> B
    B --> D[Checkout starts<br/>discount.redeem! — remaining -= 1<br/>Order created with discount_id + percentage]
    D --> G[Cancelled / expired / Stripe error<br/>pending order destroyed → release!<br/>remaining += 1]
    D --> E[Payment completes<br/>webhook marks paid]
    E --> F[Thank-you code created<br/>locked to purchased game<br/>expires in 3 months]
```

- `DiscountsController#check_discount` (`GET /discounts/check_discount?code=&game=`) — public, returns `{valid: true, percentage: n}` if the code exists, is `available?` (`remaining.positive?` **and** not expired), **and** is `valid_for_game?(game)`, else `{valid: false}`. The Stimulus controller sends the current product's `game` (from `data-discount-game`). Rate-limited to 50/hour/IP (see `security.md`).
- `Discount.redeem_code(code, game_name)` (called from `OrdersController#create`) **re-checks** `valid_for_game?` and then takes the use with `redeem!` at order time — an exhausted, expired, or wrong-game code is treated as no discount (`nil`) even if submitted directly to `POST /orders`, so the UI check can't be bypassed by crafting the request.
- A use is **taken when the checkout starts** (since 2026-10-16), so one single-use code can't discount several checkouts opened at once. `redeem!` is a single `UPDATE … WHERE remaining > 0` (race-safe) and refuses expired codes.
- The use is **given back** (`release!`, capped at `amount`) when the still-pending order is destroyed: cancel link, `checkout.session.expired`, a Stripe error at checkout, or an admin delete. An abandoned checkout holds its use until Stripe expires the session — 30 min, set via `expires_at` at checkout. `PurgeAbandonedOrdersJob` destroys anything still `pending` after 25 h in case the expiry webhook never arrived.

## Feedback & support

Both are keyed to orders by the order's **`public_id`** (not the numeric id), which is the only id a customer sees:

- **Feedback**: public `index` (paginated, 10/page), public `new`/`create` (finds `Order.find_by(public_id: params[:feedback][:public_id])`; only `rating` + `feedback` are permitted). One feedback per order (DB-unique on `order_id`). Admin can edit/delete.
- **Support message**: public `new`/`create` (order looked up by `params[:support_message][:public_id]`), admin `index/show/update(status)/destroy`. `destroy` renders nothing (no redirect).

## Admin status updates

`OrdersController#update` (admin only): `order.update!(params.expect(order: [:status]))` → redirects to `dashboard_order_path(order)`. This is how orders move `paid → processing → delivered`.
