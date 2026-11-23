require "test_helper"

# Capybara 3.40 resets the browser between tests with the CDP call
# Storage.clearDataForOrigin(origin: "*"), which Chrome 158+ rejects
# ("* is not a valid URL"), failing every test in teardown. Clear the cookies
# through WebDriver instead (local/session storage are cleared by Capybara itself).
# Remove once Capybara ships a fix.
module ChromeResetWithoutWildcardOrigin
  def execute_cdp(cmd, **params)
    return browser.manage.delete_all_cookies if cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

    super
  end
end
Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeResetWithoutWildcardOrigin)

# Browser tests (headless Chrome). Not part of `bin/rails test` — run them with
# `bin/rails test:system`.
class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  include Warden::Test::Helpers

  driven_by :selenium, using: :headless_chrome, screen_size: [1400, 1400]

  # The browser window is shared between tests; one that shrinks it must not leak.
  setup { resize_to(1400, 1400) }
  teardown { Warden.test_reset! }

  # Signs an admin in without going through the login form.
  def sign_in_admin
    admin = User.create!(email: "admin@example.com", password: "password123", admin: true)
    login_as admin, scope: :user
    admin
  end

  def resize_to(width, height = 1400)
    page.driver.browser.manage.window.resize_to(width, height)
  end
end
