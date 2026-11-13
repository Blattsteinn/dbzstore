# Be sure to restart your server when you modify this file.

# Define an application-wide content security policy.
# See the Securing Rails Applications Guide for more information:
# https://guides.rubyonrails.org/security.html#content-security-policy-header

Rails.application.configure do
  config.content_security_policy do |policy|
    # Anything without its own directive below (fetch/XHR, frames, media, workers) is same-origin only.
    policy.default_src :self
    policy.font_src    :self, :https, :data
    policy.img_src     :self, :https, :data
    policy.object_src  :none
    # Only our own origin: importmap serves every script locally, Stripe Checkout is a redirect.
    policy.script_src  :self
    policy.style_src   :self, :https
    # An injected <base> tag can't repoint our relative URLs.
    policy.base_uri    :self
    # Nobody may show the site in a frame (clickjacking).
    policy.frame_ancestors :none
    # Forms post to us only. Chrome also applies form-action to the redirect that follows
    # a form post, and the buy button (POST /orders) redirects to Stripe Checkout.
    policy.form_action :self, "https://checkout.stripe.com"
    # Browsers POST what they blocked here; CspReportsController writes it to the log.
    policy.report_uri "/csp-reports"
  end

  # Generate session nonces for permitted importmap, inline scripts, and inline styles.
  # A fresh random nonce per request. (The old `request.session.id` nonce was reused for a
  # whole session and was blank on a visitor's first request, so that page ran no JS.)
  # Safe with Turbo Drive: it ignores nonce values when comparing <head> elements.
  config.content_security_policy_nonce_generator = ->(_request) { SecureRandom.base64(16) }
  config.content_security_policy_nonce_directives = %w(script-src style-src)

  # Automatically add `nonce` to `javascript_tag`, `javascript_include_tag`, and `stylesheet_link_tag`
  # if the corresponding directives are specified in `content_security_policy_nonce_directives`.
  # config.content_security_policy_nonce_auto = true

  # Report violations without enforcing the policy.
  # config.content_security_policy_report_only = true
end
