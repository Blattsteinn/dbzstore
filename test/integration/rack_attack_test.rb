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

  test "password reset requests are throttled per email after 3 attempts" do
    3.times do
      post user_password_path, params: { user: { email: "admin@example.com" } }
      assert_not_equal 429, response.status
    end

    post user_password_path, params: { user: { email: "admin@example.com" } }
    assert_equal 429, response.status
  end
end
