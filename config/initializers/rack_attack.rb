class Rack::Attack
  # Real client IP. Rack's req.ip doesn't trust Railway's proxy range, so it returns the
  # proxy; ActionDispatch's remote_ip honours config.action_dispatch.trusted_proxies
  # (config/application.rb). ActionDispatch::RemoteIp runs before this middleware.
  client_ip = ->(req) { ActionDispatch::Request.new(req.env).remote_ip }

  # Rails routes accept an optional format (/users/sign_in.json reaches the same action),
  # so compare paths without it or a suffix would skip every throttle. The routes below
  # are also declared with `format: false`; this keeps the limits if one ever isn't.
  path = ->(req) { req.path.sub(/\.[a-z0-9]+\z/i, "") }

  # Rack's req.params doesn't read JSON bodies; Rails' parser does, so a JSON post
  # can't dodge the per-email limits. A body that can't be parsed has no email (Rails
  # answers it with 400 anyway).
  rails_params = ->(req) do
    ActionDispatch::Request.new(req.env).params
  rescue ActionDispatch::Http::Parameters::ParseError, ActionController::BadRequest
    {}
  end
  email_key = ->(value) { value.is_a?(String) ? value.downcase.strip.presence : nil }

  # The app never uses Active Storage direct uploads (admin forms upload through normal
  # form posts), but Rails mounts the endpoint for everyone: any visitor could store a
  # file in our bucket and have it served from our domain. Blocked requests get a 403.
  # The disk PUT is the upload half of the same flow for the disk service (dev/test).
  blocklist("active storage direct uploads") do |req|
    req.path.start_with?("/rails/active_storage/direct_uploads") ||
      (req.put? && req.path.start_with?("/rails/active_storage/disk/"))
  end

  # Throttle order creation by IP: max 10 attempts per hour
  throttle("orders/ip", limit: 10, period: 1.hour) do |req|
    client_ip.(req) if path.(req) == "/orders" && req.post?
  end

  # Throttle order creation by email: max 10 attempts per email per hour <-- 10 bcz stripe can be glitchy
  throttle("orders/email", limit: 10, period: 1.hour) do |req|
    if path.(req) == "/orders" && req.post?
      email_key.(rails_params.(req)["email"])
    end
  end

  throttle("discount/check_discount", limit: 50, period: 1.hour) do |req|
    client_ip.(req) if path.(req) == "/discounts/check_discount" && req.get?
  end

  # CSP violation reports are only logged; cap them so nobody can flood the log.
  throttle("csp_reports/ip", limit: 20, period: 1.minute) do |req|
    client_ip.(req) if path.(req) == "/csp-reports" && req.post?
  end

  # --- Admin sign-in / password reset (Devise) ---
  # Devise downcases + strips the email (case_insensitive_keys / strip_whitespace_keys),
  # so normalize the same way or "Admin@x.com " would get its own bucket.
  devise_email = ->(req) do
    user = rails_params.(req)["user"]
    email_key.(user["email"]) if user.respond_to?(:key?)
  end

  # Brute force against one account: 5 attempts per email per 15 minutes
  throttle("logins/email", limit: 5, period: 15.minutes) do |req|
    devise_email.(req) if path.(req) == "/users/sign_in" && req.post?
  end

  # Credential stuffing (many emails from one IP): 10 attempts per IP per 15 minutes
  throttle("logins/ip", limit: 10, period: 15.minutes) do |req|
    client_ip.(req) if path.(req) == "/users/sign_in" && req.post?
  end

  # Password reset emails: 3 per email per hour, so nobody can flood the admin inbox
  throttle("password_resets/email", limit: 3, period: 1.hour) do |req|
    devise_email.(req) if path.(req) == "/users/password" && req.post?
  end

  throttle("password_resets/ip", limit: 5, period: 1.hour) do |req|
    client_ip.(req) if path.(req) == "/users/password" && req.post?
  end

end
