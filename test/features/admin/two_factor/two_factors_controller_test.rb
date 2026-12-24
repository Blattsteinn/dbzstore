require "test_helper"

class TwoFactorsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    Rack::Attack.enabled = false
    @admin = User.create!(email: "admin@example.com", password: "password123", admin: true)
  end

  teardown { Rack::Attack.enabled = true }

  def start_setup
    sign_in @admin
    post two_factor_path, params: { password: "password123" }
    @admin.reload
  end

  test "visitors and non-admins are turned away" do
    get two_factor_path
    assert_redirected_to new_user_session_path

    user = User.create!(email: "user@example.com", password: "password123")
    sign_in user
    get two_factor_path
    assert_redirected_to root_path
    post two_factor_path, params: { password: "password123" }
    assert_redirected_to root_path
    assert_nil user.reload.otp_secret
  end

  test "setup needs the current password" do
    sign_in @admin
    post two_factor_path, params: { password: "wrong" }

    assert_redirected_to two_factor_path
    assert_equal "Wrong password.", flash[:alert]
    assert_nil @admin.reload.otp_secret
  end

  test "setup shows the QR code and turns on after a valid code" do
    start_setup
    get two_factor_path

    assert_select "img.ar-qr[src^='data:image/png;base64,']"
    assert_select "input[readonly][value='#{@admin.otp_secret}']"
    assert_match "no-store", response.headers["cache-control"]
    assert_not @admin.otp_required_for_login?

    patch two_factor_path, params: { code: @admin.current_otp }
    assert_equal "Two-factor login is on.", flash[:notice]
    assert @admin.reload.otp_required_for_login?

    get two_factor_path
    assert_select "img.ar-qr", 0
    assert_no_match @admin.otp_secret, response.body
  end

  test "a wrong code does not turn it on" do
    start_setup
    patch two_factor_path, params: { code: "x" }

    assert_not @admin.reload.otp_required_for_login?
    assert_match(/not valid/, flash[:alert])
  end

  test "the secret is only shown for ten minutes after the password" do
    start_setup

    travel 11.minutes do
      get two_factor_path
      assert_select "img.ar-qr", 0
      patch two_factor_path, params: { code: @admin.current_otp }
      assert_not @admin.reload.otp_required_for_login?
    end
  end

  test "setup cannot be restarted while it is on" do
    @admin.update!(otp_secret: User.generate_otp_secret, otp_required_for_login: true)
    secret = @admin.otp_secret
    start_setup

    assert_equal secret, @admin.otp_secret
    assert @admin.otp_required_for_login?
  end

  test "turning it off needs a valid code" do
    @admin.update!(otp_secret: User.generate_otp_secret, otp_required_for_login: true)
    sign_in @admin

    delete two_factor_path, params: { code: "x" }
    assert @admin.reload.otp_required_for_login?

    delete two_factor_path, params: { code: @admin.current_otp }
    @admin.reload
    assert_not @admin.otp_required_for_login?
    assert_nil @admin.otp_secret
  end

  test "the secret is stored encrypted" do
    start_setup
    stored = User.connection.select_value("SELECT otp_secret FROM users WHERE id = #{@admin.id}")

    assert_no_match @admin.otp_secret, stored
  end
end
