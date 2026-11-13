require "test_helper"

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
