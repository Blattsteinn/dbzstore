class Rack::Attack
  # Real client IP. Rack's req.ip doesn't trust Railway's proxy range, so it returns the
  # proxy; ActionDispatch's remote_ip honours config.action_dispatch.trusted_proxies
  # (config/application.rb). ActionDispatch::RemoteIp runs before this middleware.
  client_ip = ->(req) { ActionDispatch::Request.new(req.env).remote_ip }

  # Throttle order creation by IP: max 10 attempts per hour
  throttle("orders/ip", limit: 10, period: 1.hour) do |req|
    client_ip.(req) if req.path == "/orders" && req.post?
  end

  # Throttle order creation by email: max 10 attempts per email per hour <-- 10 bcz stripe can be glitchy
  throttle("orders/email", limit: 10, period: 1.hour) do |req|
    if req.path == "/orders" && req.post?
      req.params["email"].to_s.downcase.strip.presence
    end
  end

  throttle("discount/check_discount", limit: 50, period: 1.hour) do |req|
    client_ip.(req) if req.path == "/discounts/check_discount" && req.get?
  end

  # CSP violation reports are only logged; cap them so nobody can flood the log.
  throttle("csp_reports/ip", limit: 20, period: 1.minute) do |req|
    client_ip.(req) if req.path == "/csp-reports" && req.post?
  end

  # --- Admin sign-in / password reset (Devise) ---
  # Devise downcases + strips the email (case_insensitive_keys / strip_whitespace_keys),
  # so normalize the same way or "Admin@x.com " would get its own bucket.
  devise_email = ->(req) { req.params.dig("user", "email").to_s.downcase.strip.presence }

  # Brute force against one account: 5 attempts per email per 15 minutes
  throttle("logins/email", limit: 5, period: 15.minutes) do |req|
    devise_email.(req) if req.path == "/users/sign_in" && req.post?
  end

  # Credential stuffing (many emails from one IP): 10 attempts per IP per 15 minutes
  throttle("logins/ip", limit: 10, period: 15.minutes) do |req|
    client_ip.(req) if req.path == "/users/sign_in" && req.post?
  end

  # Password reset emails: 3 per email per hour, so nobody can flood the admin inbox
  throttle("password_resets/email", limit: 3, period: 1.hour) do |req|
    devise_email.(req) if req.path == "/users/password" && req.post?
  end

  throttle("password_resets/ip", limit: 5, period: 1.hour) do |req|
    client_ip.(req) if req.path == "/users/password" && req.post?
  end

end
