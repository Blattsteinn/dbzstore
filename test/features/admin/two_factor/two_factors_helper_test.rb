require "test_helper"

class TwoFactorsHelperTest < ActionView::TestCase
  test "the QR code is a PNG image" do
    user = User.new(email: "admin@example.com", otp_secret: User.generate_otp_secret)
    image = Nokogiri::HTML.fragment(two_factor_qr(user)).at("img")
    png = Base64.decode64(image["src"].delete_prefix("data:image/png;base64,"))

    assert png.b.start_with?("\x89PNG".b)
    assert_equal "ar-qr", image["class"]
  end
end
