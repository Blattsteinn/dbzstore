Stripe.api_key = ENV["STRIPE_SECRET_KEY"]

# Pinned, so our API calls (and the objects they return) keep one shape until we choose to
# move. This is the version stripe-ruby 13.5 was built for - when upgrading the gem, set
# it to the new gem's Stripe::ApiVersion::CURRENT and re-test checkout.
# Webhook payloads follow the API version of the webhook endpoint (Stripe dashboard >
# Developers > Webhooks), which should be set to the same version.
Stripe.api_version = "2025-02-24.acacia"

# Bound the blocking Stripe API calls so a hung upstream can't stall the web
# threads (only 5 in production). Defaults are 30s open / 80s read.
Stripe.open_timeout = 10
Stripe.read_timeout = 30

# Without these the shop takes no payments (and a missing webhook secret only shows up as
# failing webhooks), so refuse to boot. The Docker build precompiles assets with
# SECRET_KEY_BASE_DUMMY and no real secrets - skip the check there.
if Rails.env.production? && ENV["SECRET_KEY_BASE_DUMMY"].blank?
  missing = %w[STRIPE_SECRET_KEY STRIPE_WEBHOOK_SECRET].select { |name| ENV[name].blank? }
  raise "Missing Stripe configuration: #{missing.join(', ')}" if missing.any?
end
