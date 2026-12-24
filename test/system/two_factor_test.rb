require "application_system_test_case"

class TwoFactorTest < ApplicationSystemTestCase
  test "an admin sets up two-factor login, signs in with a code and turns it off" do
    admin = sign_in_admin
    visit two_factor_path
    fill_in "Current password", with: "password123"
    click_on "Continue"

    assert_selector "img.ar-qr"
    assert_operator page.evaluate_script("document.querySelector('img.ar-qr').naturalWidth"), :>, 0
    fill_in "Authenticator code", with: admin.reload.current_otp
    click_on "Turn on"
    assert_text "Two-factor login is on."

    Warden.test_reset!
    page.driver.browser.manage.delete_all_cookies
    admin.reload.update!(consumed_timestep: nil)

    visit new_user_session_path
    fill_in "Email", with: admin.email
    fill_in "Password", with: "password123"
    fill_in "Authenticator code (if enabled)", with: admin.current_otp
    click_on "Log in"
    assert_current_path root_path

    admin.reload.update!(consumed_timestep: nil)
    visit two_factor_path
    fill_in "Authenticator code", with: admin.current_otp
    click_on "Turn off…"
    within("dialog[open]") { click_on "Turn off" }
    assert_text "Two-factor login is off."
    assert_not admin.reload.otp_required_for_login?
  end
end
