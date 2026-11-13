require "test_helper"

# Rack::Attack counts in Rails.cache, which is a :null_store in test, so these
# tests swap in a real memory store to make the throttles actually fire.
class RackAttackTest < ActionDispatch::IntegrationTest
  setup do
    @original_store = Rack::Attack.cache.store
    Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new
  end

  teardown do
    Rack::Attack.cache.store = @original_store
  end

  def attempt_sign_in(email)
    post user_session_path, params: { user: { email: email, password: "wrong-password" } }
  end

  test "sign-in is throttled per email after 5 attempts" do
    5.times do
      attempt_sign_in("admin@example.com")
      assert_not_equal 429, response.status
    end

    attempt_sign_in("admin@example.com")
    assert_equal 429, response.status
  end

  test "sign-in email throttle ignores case and surrounding whitespace" do
    5.times { attempt_sign_in("admin@example.com") }

    attempt_sign_in("  ADMIN@Example.com ")
    assert_equal 429, response.status
  end

  test "sign-in email throttle does not block a different email" do
    5.times { attempt_sign_in("admin@example.com") }

    attempt_sign_in("other@example.com")
    assert_not_equal 429, response.status
  end

  test "sign-in is throttled per IP after 10 attempts across emails" do
    10.times do |i|
      attempt_sign_in("user#{i}@example.com")
      assert_not_equal 429, response.status
    end

    attempt_sign_in("fresh@example.com")
    assert_equal 429, response.status
  end

  test "IP throttles key on the visitor behind Railway's proxy, not the proxy" do
    via_proxy = ->(client) { { "X-Forwarded-For" => "#{client}, 100.64.0.7" } }

    10.times do |i|
      post user_session_path, params: { user: { email: "user#{i}@example.com", password: "x" } },
                              headers: via_proxy.("203.0.113.1")
    end
    post user_session_path, params: { user: { email: "fresh@example.com", password: "x" } },
                            headers: via_proxy.("203.0.113.1")
    assert_equal 429, response.status

    # Same proxy, different visitor: own bucket
    post user_session_path, params: { user: { email: "other@example.com", password: "x" } },
                            headers: via_proxy.("198.51.100.2")
    assert_not_equal 429, response.status
  end

  test "password reset requests are throttled per email after 3 attempts" do
    3.times do
      post user_password_path, params: { user: { email: "admin@example.com" } }
      assert_not_equal 429, response.status
    end

    post user_password_path, params: { user: { email: "admin@example.com" } }
    assert_equal 429, response.status
  end

  test "a JSON-body login counts towards the per-email limit" do
    5.times do
      post user_session_path, params: { user: { email: "admin@example.com", password: "x" } }, as: :json
      assert_not_equal 429, response.status
    end

    post user_session_path, params: { user: { email: "admin@example.com", password: "x" } }, as: :json
    assert_equal 429, response.status
  end

  test "a JSON-body checkout counts towards the per-email limit" do
    10.times { post orders_path, params: { email: "buyer@example.com" }, as: :json }

    post orders_path, params: { email: "Buyer@example.com" }, as: :json
    assert_equal 429, response.status
  end

  test "a format suffix does not reach the rate-limited actions" do
    post "/users/sign_in.json", params: { user: { email: "admin@example.com", password: "x" } }
    assert_response :not_found

    post "/users/password.json", params: { user: { email: "admin@example.com" } }
    assert_response :not_found

    post "/orders.json", params: { email: "buyer@example.com" }
    assert_response :not_found

    get "/discounts/check_discount.json", params: { code: "X" }
    assert_response :not_found
  end

  test "a format suffix still counts towards the throttle" do
    # Different emails, so only the per-IP limit is in play (a request stopped by the
    # per-email throttle isn't counted by the ones after it).
    10.times { |i| post "/users/sign_in.json", params: { user: { email: "u#{i}@example.com", password: "x" } } }

    post "/users/sign_in.json", params: { user: { email: "other@example.com", password: "x" } }
    assert_equal 429, response.status
  end

  test "a malformed JSON body does not crash the throttles" do
    # Straight through the middleware: in the test environment Rails' own error page
    # for an unparseable body fails to render, which would hide what we're checking.
    env = Rack::MockRequest.env_for("/users/sign_in", method: "POST", input: "{not json",
                                    "CONTENT_TYPE" => "application/json")
    status, = Rack::Attack.new(->(_env) { [200, {}, ["ok"]] }).call(env)

    assert_equal 200, status
  end

  test "Active Storage direct uploads are blocked" do
    blob = { filename: "x.png", byte_size: 4, checksum: "abc", content_type: "image/png" }

    assert_no_difference "ActiveStorage::Blob.count" do
      post "/rails/active_storage/direct_uploads", params: { blob: blob }
      assert_response :forbidden

      post "/rails/active_storage/direct_uploads.json", params: { blob: blob }
      assert_response :forbidden
    end

    put "/rails/active_storage/disk/some-token", params: "data"
    assert_response :forbidden
  end

  test "stored images are still served" do
    blob = ActiveStorage::Blob.create_and_upload!(
      io: StringIO.new("not really a png"), filename: "x.png", content_type: "image/png")

    get rails_storage_proxy_path(blob)
    assert_response :success
  end

  test "CSP reports are throttled per IP after 20 a minute" do
    20.times do
      post "/csp-reports", params: "{}", headers: { "CONTENT_TYPE" => "application/csp-report" }
      assert_not_equal 429, response.status
    end

    post "/csp-reports", params: "{}", headers: { "CONTENT_TYPE" => "application/csp-report" }
    assert_equal 429, response.status
  end
end
