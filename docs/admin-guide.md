# Admin guide

How to run the shop day-to-day. Written for a human (the owner or a trusted friend), not for code changes.

> You need a user account with the `admin` flag set to `true`. There's no UI to grant admin — it's a DB flag on `users`.

## Logging in

1. Visit the site root (the games page; pick a game to reach e.g. `/dokkan/products`).
2. Go to `/dashboard` — you'll be asked to sign in (Devise).
3. Sign in with your account email + password.

If you're not an admin you'll be bounced back to the storefront with *"You must be an admin"*.

## Dashboard overview

The admin is its own shell: a sidebar grouped into **Sales** (Overview, Orders, Analytics), **Catalog** (Products, Games, Discounts) and **Content** (FAQ, Feedback, Support). The Orders item shows how many orders are pending; Support shows open messages. *View store* at the bottom goes back to the storefront.

`/dashboard` reports the **last 7 days** by default; switch to 30 days or 12 months in the top right (stats cached ~5 min):
- **Revenue** — sum of paid order items placed in the period, with the change vs the previous period and a small trend line
- **Orders**, **Visitors**, **Product views** — same idea; Product views also names the most viewed product
- **Latest orders** — orders in the period; if there were none it says so and shows the most recent ones instead
- **Needs attention** — pending orders, live variants with 3 or fewer units/codes left (*Add codes* opens the editor), and multi-use discount codes that are used up or expire within 7 days
- Click the Visitors or Product views card (or *Analytics* in the sidebar) for the full analytics page.

## Managing games

**Dashboard → Games** (`/dashboard/games`).

- The list shows each game's cover image, display name, URL slug and product count.
- **New game** — set the *Display name* (e.g. "DBZ Dokkan Battle"), the *URL slug* (lowercase letters, digits, dashes; the store page becomes `/slug/products`) and optionally a *Cover image* (PNG/JPEG/WebP/GIF, landscape ~16:9). The game shows up on the games page and in the nav right away.
- **Edit** — change the name, slug or image, or tick *Remove image*. Changing the slug moves that game's products and discount codes to the new slug, but old links stop working. Games without an uploaded image fall back to the built-in `<slug>.jpg` art (currently Dokkan and Legends), then to a placeholder.
- **Delete** — in the row's ⋯ menu; disabled (with the reason) while the game still has products. Deleting a game also deletes its tags. The slug warning in the editor appears only once you actually change the slug.

## Managing products

**Dashboard → Products** (`/dashboard/productss` — yes, three s's, that's the real URL).

- The list shows each product with its variant count and tags, **visibility** badge, **tier**, price range across variants (`€5.99–€89.99`) and total stock (*Low* in amber when a variant has 3 or fewer left). Search, the game select and the visibility filter apply as soon as you change them.
- **Reorder** (top right) switches to a list you drag into store order (or focus a handle and use the arrow keys), then *Save order*.
- **Tags** tab — the game's tags with how many products use them; add or delete tags there.
- **Create** — *New product* asks for title, game, visibility, tier and delivery type, then opens the editor for variants, codes, tags, images and descriptions.
- **Edit** — click anywhere on the row to open the editor. Changes show *Unsaved changes* in the bar at the top until you press *Save changes*; leaving the page first asks to confirm. Removing a variant, code, image or description uses its trash button — the row is struck through until you save (click *Undo* to keep it). Visibility and **Tier** (Common / Rare / Epic — the badge shoppers see on the card) are set in the *General* section; tags attached in the *Tags* section show on the storefront as stat chips (a leading number becomes the chip value, e.g. "14,000 stones"; names containing "stone" get the gold gem); localized descriptions start collapsed. Hidden products don't appear on the storefront but keep their URL.
- **Duplicate** — in the row's ⋯ menu; makes a copy including all variants (title gets `" Copy"` appended) so you can clone a product and tweak it.
- **Delete** — from the row's ⋯ menu or the editor's **Danger zone**; a dialog names the product before anything is removed (product, variants and images). **Past orders are preserved** (order items keep a price snapshot).

**Variants** carry the real sellable info: `title`, `price` (typed in euros, e.g. `12.99`; stored in cents), `stock` (for code-delivered products, stock is the number of codes). Stock is what decrements on each paid order.

## Managing orders

**Dashboard → Orders** (`/dashboard/orders`) — status tabs with counts above the table, plus search by e-mail, Discord/Instagram handle or order ID. Hover an order ID to copy it; the ⋯ menu copies the whole row for Excel or deletes the order.

- Click a row to open the order: items (with the code delivered, for code products), customer e-mail and handle, discount used, and the status form.
- **Advance the status**: `paid → delivered`. Use `refunded` if you refund via Stripe. Older orders may still show *Processing* or *Cancelled*; those statuses can no longer be chosen.
- When an order is marked `paid` (by the Stripe webhook), the customer gets an email, you get a notification email, variant stock is decremented, (a discount code's use is taken when the customer starts checkout, and handed back automatically if they cancel or the checkout expires). You only handle fulfillment after that.

## Discounts

**Dashboard → Discounts** (`/dashboard/discount_index`).

- Create a code with a **Discount (%)** and a **Usage limit** (how many uses to issue); *Uses left* starts equal to the limit. The list shows uses as "0 of 10 used", the real expiry date and a status (Active / Used up / Expired).
- **Game lock** — pick a game to restrict the code to that game's products, or leave it blank to allow any game. A Dokkan code can't be used on a Legends product.
- **Expiry** — set an end date, or leave it blank to default to **3 months from creation**. Expired codes are rejected.
- Customers type the code on the product page — it shows the % off before they pay.
- A use is consumed **only when a payment completes** (not when the code is merely previewed/entered).
- Codes are checked against `remaining`, the expiry date, and the current product's game; exhausted, expired, or wrong-game codes all show as invalid.
- Each completed purchase automatically emails the customer a one-time **20% thank-you code locked to the game they bought**, valid for 3 months.

## FAQs

**Dashboard → FAQs** (`/dashboard/faq_index`). Add/edit/remove question-answer pairs; shown publicly on the FAQ page.

## Feedback

**Dashboard → Feedback** (`/dashboard/feedback_index`). Public visitors can leave one rating (1–5) + comment per order using the order's code (the 20-char `public_id` they received). Review these, and edit/delete as needed (e.g. spam).

## Support messages

**Dashboard → visitors/support** — support messages submitted via the contact form are keyed to an order. Open them, reply (status update), and close them out. There's an open-messages counter in the sidebar.

## Analytics

**Dashboard → Analytics** (`/dashboard/analytics`) — one page with three tabs you can switch between: **Traffic**, **Sales**, and **Product Views**.

- **Traffic** (default) — opens to **Today**. Use the **Today / Week / Month / Year** quick range (always ending today), or pick a custom **start/end date**. Group the unique-visitors chart by **hour, day, or week** (the granularity auto-coarsens for long ranges). The unique visitor stat compares with the immediately preceding period of equal length. Hover over a date or chart point to see the date and visitor count. Below are **top referrers, browsers, devices, operating systems, and countries**, plus a paginated visit log with geolocation (country/city) from the MaxMind DB and referrer/landing page.
- **Sales** — opens to the last **7 days**. Shows selected-range sales and revenue across paid/processing/delivered orders, with a daily-by-default revenue chart (select hour/day/week; long ranges auto-coarsen) and per-product breakdown. Hover over a date or chart point to see the date, number of sales, and revenue.
- **Product Views** — for the selected range: the most-viewed products and a paginated log of `"Viewed product"` events (country/device/browser/IP).

Useful for spotting bot traffic, where customers come from, and what sells. The old `/dashboard/visitors` and `/dashboard/product_views` URLs redirect here.

Dashboard dates read `30 Sep 2026, 06:15`; prices always `€1,284.50`.

## Things that look like bugs but are intentional

- The products dashboard URL really is `/dashboard/productss` (typo in routes). Don't be surprised.
- Emails to you arrive under subject *"Order received, {price} EUR"*; customer emails under *"Order {public_id} delivery"*.
- There's no cart and no wishlist UI, even though the README mentions them.
