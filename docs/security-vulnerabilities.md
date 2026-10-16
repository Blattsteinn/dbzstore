# Security vulnerabilities — known and likely

This is a working list of security (and money-integrity) risks found by reading the code on 2026-10-16. Each entry gives its location, what can go wrong, and a recommended fix. Items are ranked by **real-world impact for this shop**, not by textbook CVSS.

For the security model itself (auth, rate limits, honeypot, webhook verification), see [`security.md`](security.md).

| # | Severity | Issue | Status |
|---|---|---|---|
| 1 | **High** | Customer can pay for an order that no longer exists (cancel link doesn't close the Stripe session) | Open |
| 2 | **High** | Admin account protection is thin: 6-char passwords, no 2FA, account enumeration | Partly fixed (rate limiting added) |
| 3 | **Medium** | Duplicate `checkout.session.completed` re-processes fulfilled orders | Open |
| 4 | **Medium** | Single-use discount codes can be used on many simultaneous checkouts | Open |
| 5 | **Medium** | CSP allows scripts from *any* HTTPS host; nonce is the session id | Open |
| 6 | **Medium** | Rate limits depend on the client IP being correct behind Railway/Thruster | Verify |
| 7 | **Low–Med** | Fake reviews: feedback accepted for unpaid (pending) orders | Open |
| 8 | **Low–Med** | Discount code guessing (50/hr/IP; human-readable admin codes) | Open |
| 9 | Low | Pending-order spam / DB bloat | Accepted |
| 10 | Low | Raw Stripe error messages shown to customers | Open |
| 11 | Low | Analytics IP is taken from a client-controlled header | Open |
| 12 | Low | `Discount#percentage` is not validated | Open |
| 13 | Low | Malformed public form posts raise 500s | Open |
| 14 | Compliance | Personal data (emails, IPs, geolocation) has no retention policy | Open |

---

## 1. Customer can pay for an order that no longer exists — High

**Where:** `OrdersController#cancel_stripe_checkout` (`app/controllers/orders_controller.rb:85`), `StripeWebhooksController#create` (`app/controllers/stripe_webhooks_controller.rb:22`).

Stripe's "back" link sends the customer to `cancel_url`, which **destroys** the pending order. Visiting `cancel_url` does not expire the Stripe Checkout Session, though. The session stays payable until it expires (24 h by default). If the customer presses the browser's Back button, or reopens the Stripe tab, and pays:

- the webhook's `Order.find_by(stripe_session_id:)` returns nil → `return unless order` → Stripe gets a 2xx;
- **money is captured, but no order, no stock decrement, and no emails exist.** Nothing is logged.

The cancel route is also a `GET` with side effects. Link prefetchers, email/chat link scanners, or anyone holding the URL can cancel a pending order.

**Fix:**
- In `cancel_stripe_checkout`, call `Stripe::Checkout::Session.expire(@order.stripe_session_id)` before destroying (rescue `Stripe::InvalidRequestError` if it's already complete). Better still, mark the order `cancelled` rather than destroying it.
- In the webhook, when no order matches a `checkout.session.completed`, **log loudly and email the owner** (`ToSelfMailer`) with the session id / customer email so the payment can be refunded or fulfilled.

## 2. Admin account protection is thin — High

**Where:** `config/initializers/devise.rb`, `app/models/user.rb`.

The admin account controls products, prices, discounts, and all customer orders/emails, so it's the most valuable target.

- ✅ **Fixed 2026-10-16:** sign-in is now rate-limited: 5 attempts per email / 15 min and 10 per IP / 15 min. Password-reset requests are limited to 3 per email / hour and 5 per IP / hour (`config/initializers/rack_attack.rb`, tests in `test/integration/rack_attack_test.rb`).
- `config.password_length = 6..128`: a 6-character admin password is allowed. Raise the minimum to 12+ and make sure the real admin password is long and unique.
- **No 2FA.** Consider `devise-two-factor` (TOTP) for admin users. It's the single biggest upgrade here.
- **Account enumeration:** `config.paranoid` is off, so "forgot password" reveals whether an email exists. That lets an attacker confirm the admin email before brute-forcing. Set `config.paranoid = true`.
- No `:lockable`. The rate limit covers most of this. Note the trade-off: the per-email throttle lets anyone who knows the admin email block sign-in for up to 15 minutes.
- `remember_for` defaults to 2 weeks. Consider `:timeoutable` (e.g. 30 min idle) for admin sessions, or a shorter `remember_for`.
- The admin's **email inbox** (password reset) and the **Resend / Stripe / Railway / Cloudflare accounts** are equally sensitive. Turn on 2FA everywhere.

## 3. Duplicate webhook re-processes fulfilled orders — Medium

**Where:** `app/controllers/stripe_webhooks_controller.rb:23`.

The idempotency guard is `return if order.paid?`, and `paid?` is `status == "paid"`. Once the admin moves an order to `processing` / `delivered` / `refunded` / `cancelled`, a repeat `checkout.session.completed` passes the guard. Stripe does deliver duplicates and retries. A repeat:

- sets the status **back to `paid`** (losing the fulfillment state, or "un-refunding" it),
- decrements stock again,
- creates another 20 % thank-you code and re-sends both emails.

Two near-simultaneous deliveries can also race past the check, because nothing locks the row.

It is not attacker-triggerable, since events are signature-verified. It is a real integrity bug, though.

**Fix:** `return unless order.status == "pending"` and process inside `order.with_lock { … }`. Optionally store processed `event.id`s.

## 4. Single-use discount codes are reusable in parallel — Medium

**Where:** `OrdersController#set_discount` (`orders_controller.rb:122`), `order.discount&.redeem!` (`stripe_webhooks_controller.rb:47`).

`available?` is checked when the checkout starts, but `remaining` is only decremented when payment completes. A buyer can open N checkouts with the same 1-use code (e.g. the 20 % thank-you code) and pay all of them. Every order gets the discount. `redeem!` just returns `false` for the 2nd+ and nobody is told.

**Fix:** reserve the code at order creation with an atomic `Discount.where(id:, remaining: 1..).update_all("remaining = remaining - 1")` (reject if 0 rows updated), and release it in `cancel_stripe_checkout` / `checkout.session.expired`. A lighter option: in the webhook, when `redeem!` returns false, flag the order for the admin.

## 5. Weak Content-Security-Policy — Medium

**Where:** `config/initializers/content_security_policy.rb:13,20`.

- `script_src :self, :https` allows a `<script src="https://anything">` from **any** HTTPS origin. If an XSS bug ever lands, the CSP won't stop it, and the nonce adds nothing.
- The nonce is `request.session.id`. It's the same for every page of a session (nonces should be per-request), and it's blank on a visitor's first request (see AGENTS.md Gotcha #18).

**Fix:** use `->(request) { SecureRandom.base64(16) }` as the nonce generator. Drop `:https` from `script_src` (Stripe Checkout is a redirect, so no third-party JS is needed) and list any genuinely required hosts explicitly. Add a `report_uri` to see violations. Test the storefront and dashboard after the change, since importmap and inline scripts depend on the nonce.

## 6. Rate limits depend on the right client IP — Medium (verify)

**Where:** `config/initializers/rack_attack.rb` (all `req.ip` throttles).

`Rack::Request#ip` walks `X-Forwarded-For` and skips only private-range proxies (10/8, 172.16/12, 192.168/16, 127/8). Behind Railway's edge plus Thruster:

- if the hop Puma sees isn't in those ranges (e.g. 100.64/10 CGNAT), **every visitor shares one IP bucket**. Real customers then get 429s on `/orders` after 10 checkouts/hour site-wide;
- if extra hops are trusted wrongly, an attacker can spoof `X-Forwarded-For` and bypass IP limits.

**Check:** log `request.ip` and `request.remote_ip` from two different networks in production. If they show the proxy, configure trusted proxies (`config.action_dispatch.trusted_proxies`) and key throttles on `ActionDispatch::Request.new(req.env).remote_ip`. IP throttles are always bypassable with rotating IPs anyway. The email-keyed throttles are the stronger ones for login.

## 7. Fake reviews on unpaid orders — Low–Medium

**Where:** `app/controllers/feedbacks_controller.rb:18`, `app/controllers/support_messages_controller.rb:21`.

Feedback (and support messages) are accepted for **any** order `public_id`, whatever its status. A pending order's `public_id` is visible to its creator (it's in the Stripe page's back/cancel link). Someone can start a checkout, copy the id, and publish a 5-star (or 1-star) review on `/feedbacks` without paying. The review disappears when the session expires (the order and its feedback are destroyed), and the IP throttles allow ~5/hr/IP.

**Fix:** only accept feedback when `order.status.in?(%w[paid processing delivered])`.

## 8. Discount code guessing — Low–Medium

**Where:** `DiscountsController#check_discount`, `config/initializers/rack_attack.rb`.

`check_discount` allows **50 guesses/hour/IP**. The docs previously claimed 2/hr, so decide which number you want. Thank-you codes are 10 random alphanumerics (safe), but **admin-made codes like `WELCOME10` are easy to guess**. Codes can also be tested via `POST /orders`, because the Stripe page shows the discounted price (10/hr/IP).

**Fix:** pick a deliberate limit (≈10/hr is plenty for real shoppers). Give admin codes a random suffix (`SUMMER-7KQ2P`), and lock high-value codes to a game with a low `amount`.

## 9. Pending-order spam — Low (accepted)

Each `POST /orders` creates a DB row, a Stripe session, and busts the dashboard stats cache. With rotating IPs and emails, an attacker can bloat `orders` and the dashboard. The honeypot plus 10/hr IP/email throttles cover casual bots. Pending orders are cleaned up when Stripe sends `checkout.session.expired`.

## 10. Stripe error text shown to customers — Low

**Where:** `orders_controller.rb:81`. The flash shows `"Error: #{e.message}"`. Stripe messages can reveal API/account details. Show a generic message and keep `e.message` in the log only.

## 11. Analytics IP from client-controlled header — Low

**Where:** `config/initializers/ahoy.rb:3`. The visit IP is the **first** `X-Forwarded-For` entry, which the client controls. Visitor country/city stats can be forged, and junk IPs get stored. Use `request.remote_ip` once trusted proxies are configured (#6).

## 12. `Discount#percentage` not validated — Low

**Where:** `app/models/discount.rb`. An admin typo of `150` gives a negative `unit_amount` (Stripe error at checkout). `100` makes the item free. Add `validates :percentage, numericality: { only_integer: true, in: 1..90 }` (or whatever cap you want).

## 13. Malformed public posts raise 500s — Low

`params[:feedback][:public_id]` and `params[:support_message][:public_id]` raise `NoMethodError` when the outer key is missing (bots, scanners). It's not exploitable, but it creates error-tracker noise. Use `params.dig(:feedback, :public_id)`.

## 14. Personal data retention — Compliance (GDPR)

The shop sells in EUR to EU customers and stores order emails, Ahoy visits with IPs, and city-level geolocation indefinitely. Emails are filtered from logs (good). Decide on retention (e.g. purge `ahoy_visits` IPs after 90 days, or enable Ahoy `mask_ips`), and make sure `/privacy` describes what's collected.

---

## Already in good shape

- Stripe webhook signature verification; CSRF on everything else.
- Strong params with `params.expect`; no raw SQL interpolation, `html_safe`, or `raw` in app code (`<%==` is only used for Pagy nav).
- Markdown is rendered with `filter_html` and then `sanitize`.
- `config.hosts` allowlist (prevents host-header poisoning of password-reset links), `force_ssl`, and a fixed mailer host.
- Secrets: `.env*` and `config/*.key` are gitignored and none are tracked.
- Image uploads are admin-only and restricted to PNG/JPEG/WebP/GIF (no SVG). EXIF is stripped from variants.
- `brakeman` and `bundler-audit` run in `bin/ci`. Keep them, and keep `libvips`/the base Docker image updated.

## Maintenance

When you fix an item, set its **Status** in the table, add a line to the item, and update [`security.md`](security.md) if behavior changed.
