# Testing

How to run and write tests, and the honest state of coverage.

## Running tests

```bash
bin/rails test                        # whole suite
bin/rails test test/controllers/orders_controller_test.rb   # single file
bin/rails test test/controllers/orders_controller_test.rb:12   # single test by line
```

The full CI gate (also runs tests) is `bin/ci` — see `config/ci.rb`.

## Current state (be honest about it)

- **Only two controller tests are real and comprehensive:**
  - `test/controllers/discounts_controller_test.rb` — admin/user/auth flows, CRUD, `remaining` defaults to `amount`, game-locked creation, invalid params, and `check_discount` validation (public access; `valid` + `percentage` for an available code; `invalid` for unknown, exhausted, **expired**, and **wrong-game** codes).
  - `test/models/discount_test.rb` — `available?`/`expired?`/`valid_for_game?`, the 3-month `expires_at` default, `redeem!` (takes one use, refuses expired/exhausted codes) and `release!` (capped at `amount`).
  - `test/controllers/orders_controller_test.rb` — checkout via stubbed Stripe (`Stripe::Checkout::Session.stub` with `minitest/mock`), honeypot, input validation, order + order_item creation, cancel flow, admin status update, and **discount application at checkout**: a valid code applies the discount to the order (`discount_id`/`discount_percentage`) and to the Stripe `unit_amount` (1000 → 800 at 20% off); unknown, missing, exhausted, expired, or wrong-game codes keep the full price.
- **Everything else is an empty scaffold** (model tests, mailer tests, most controller tests just contain `# test "the truth"` comments). `test/integration/` is empty. There are **no system tests**.
- **Mailer previews**: `test/mailers/previews/purchase_success_mailer_static_preview.rb` and `purchase_success_mailer_serial_preview.rb` (with and without a code) are functional (use the newest order whose product and variant still exist: `Order.joins(order_items: [:product, :variant]).last`); `to_self_mailer_preview.rb` is empty.

## Fixtures & data (read this before writing tests)

- `test_helper.rb` has **`fixtures :all` commented out** — fixtures are NOT loaded automatically.
- Most fixtures in `test/fixtures/` are empty templates (`one: {}`). Only `games.yml` has real data (`dokkan`, `legends`).
- **No factory gem** is installed.
- → The established pattern is to **create records inline in the test** (`Product.create!(...)`, `Order.create!(...)`, etc.). Follow that; don't assume fixtures exist.

## How to test the checkout without real Stripe

The orders test stubs the Stripe call so no network/keys are needed:

```ruby
session = Stripe::Checkout::Session.new(id: "cs_test_123", url: "https://checkout.stripe.com/...")
Stripe::Checkout::Session.stub(:create, session) do
  post orders_url, params: { email: "a@b.com", variant_id: variant.id, quantity: 1 }
end
```

Requires `minitest/mock` (in the test group of the Gemfile).

## Testing the webhook

`StripeWebhooksController` verifies signatures, so to test it you either:
- generate a real signature with `Stripe::Webhook` + a test secret, or
- stub `Stripe::Webhook.construct_event` to return a fabricated `event` object.

`test/controllers/stripe_webhooks_controller_test.rb` covers `checkout.session.completed` (stock decrement, `paid`, emails, thank-you code, duplicate events for delivered/refunded orders being no-ops) and `checkout.session.expired` (pending order destroyed, discount use given back). `test/integration/rack_attack_test.rb` covers the throttles (incl. proxy-aware client IP) `test/jobs/` covers `PurgeAbandonedOrdersJob` (25 h cutoff, discount use freed, non-pending untouched) and `PrunePersonalDataJob` (30-day IP masking, IPv6, junk values), and `test/integration/content_security_policy_test.rb` the CSP (`script-src 'self'`, per-request nonce matching the `csp-nonce` meta tag).

## Known bugs documented by tests

`orders_controller_test.rb` includes a test (*"cancel does not destroy a non-pending order"*) that documents a **known 500** — `OrdersController#cancel_stripe_checkout`'s else-branch (order not pending) redirects to `instructions_url`, but there's no template for that action rendering, causing a missing-template error. If you fix it, update the test to assert the expected behavior.

## Writing new tests: quick template

```ruby
require "test_helper"

class SomeControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "admin can do the thing" do
    admin = User.create!(email: "admin@x.com", password: "password", admin: true)
    sign_in admin
    # create inline records, then assert
  end
end
```
