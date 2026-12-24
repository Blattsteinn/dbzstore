require "test_helper"

class SignInTest < ActionDispatch::IntegrationTest
  setup do
    Rack::Attack.enabled = false
    @admin = User.create!(email: "admin@example.com", password: "password123", admin: true)
  end

  teardown { Rack::Attack.enabled = true }

  def turn_on_two_factor
    @admin.update!(otp_secret: User.generate_otp_secret, otp_required_for_login: true)
  end

  def sign_in_with(**attributes)
    post user_session_path, params: { user: { email: @admin.email, password: "password123" }.merge(attributes) }
  end

  def assert_signed_in
    get dashboard_path
    assert_response :success
  end

  def assert_signed_out
    get dashboard_path
    assert_redirected_to new_user_session_path
  end

  test "without two-factor the password is enough" do
    sign_in_with(otp_attempt: "")
    assert_signed_in
  end

  test "with two-factor a valid code signs in" do
    turn_on_two_factor
    sign_in_with(otp_attempt: @admin.current_otp)
    assert_signed_in
  end

  test "with two-factor a missing, empty or wrong code does not sign in" do
    turn_on_two_factor

    sign_in_with
    assert_response :unprocessable_content
    assert_signed_out

    sign_in_with(otp_attempt: "")
    assert_signed_out

    sign_in_with(otp_attempt: @admin.current_otp == "000000" ? "111111" : "000000")
    assert_signed_out
  end

  test "a valid code with a wrong password does not sign in" do
    turn_on_two_factor

    sign_in_with(password: "wrong", otp_attempt: @admin.current_otp)
    assert_signed_out
  end

  test "a code works only once" do
    turn_on_two_factor
    code = @admin.current_otp

    sign_in_with(otp_attempt: code)
    assert_signed_in
    delete destroy_user_session_path

    sign_in_with(otp_attempt: code)
    assert_signed_out
  end

  test "a wrong password, a wrong code and an unknown email look the same" do
    turn_on_two_factor

    messages = [ { password: "wrong" }, { otp_attempt: "x" }, { email: "nobody@example.com" } ].map do |attributes|
      sign_in_with(**attributes)
      css_select(".flash-stack .alert").text.squish
    end

    assert messages.first.present?
    assert_equal 1, messages.uniq.size
  end

  test "remember me lasts one week" do
    sign_in_with(remember_me: "1")
    remembered = cookies["remember_user_token"]
    assert remembered.present?

    travel 6.days do
      reset!
      cookies["remember_user_token"] = remembered
      assert_signed_in
    end

    travel 8.days do
      reset!
      cookies["remember_user_token"] = remembered
      assert_signed_out
    end
  end

  test "there is no password reset" do
    get "/users/password/new"
    assert_response :not_found
    post "/users/password", params: { user: { email: @admin.email } }
    assert_response :not_found

    get new_user_session_path
    assert_select "a", text: /forgot/i, count: 0
    assert_select "h1", 1
    assert_select "input[name='user[otp_attempt]'][autocomplete='one-time-code']"
  end
end
