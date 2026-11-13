require "test_helper"
require "minitest/mock"

# What a visit may keep (docs/data-collection.md): country, OS, device type,
# landing-page path and an anonymous token. Never the IP, user agent, referrer or query string.
class VisitPrivacyTest < ActionDispatch::IntegrationTest
  # Ahoy drops visits from the default "Rails Testing" user agent as bots.
  BROWSER_UA = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
  VISITOR_IP = "203.0.113.9"

  setup do
    Game.find_or_create_by!(name: "dokkan") { |game| game.official_name = "DBZ Dokkan Battle" }
  end

  def visit_page(ip: VISITOR_IP)
    get "/dokkan/products?utm_source=newsletter&ref=tracking-id-123", headers: {
      "User-Agent" => BROWSER_UA,
      "X-Forwarded-For" => ip,
      "Referer" => "https://search.example/results?q=dokkan+account"
    }
    assert_response :ok
    Ahoy::Visit.order(:id).last
  end

  test "a visit stores the country, OS, device type and landing path" do
    looked_up = nil
    lookup = ->(ip) { looked_up = ip; [Struct.new(:country).new("Italy")] }

    visit = nil
    Geocoder.stub :search, lookup do
      assert_difference "Ahoy::Visit.count", 1 do
        visit = visit_page
      end
    end

    assert_equal VISITOR_IP, looked_up
    assert_equal "Italy", visit.country
    assert_equal "Desktop", visit.device_type
    assert visit.os.present?
    assert_equal "/dokkan/products", visit.landing_page
    assert visit.visitor_token.present?
  end

  test "a visit stores no IP, user agent, referrer or query string" do
    visit = Geocoder.stub(:search, ->(_ip) { [Struct.new(:country).new("Italy")] }) { visit_page }

    stored = visit.attributes.values.compact.join(" ")
    assert_not_includes stored, VISITOR_IP
    assert_not_includes stored, "203.0.113"
    assert_not_includes stored, "Mozilla"
    assert_not_includes stored, "search.example"
    assert_not_includes stored, "utm_source"
    assert_not_includes stored, "tracking-id-123"
  end

  test "the product-view event stores no IP or user agent either" do
    Geocoder.stub(:search, ->(_ip) { [] }) { visit_page }

    stored = Ahoy::Event.order(:id).last.attributes.values.compact.join(" ")
    assert_not_includes stored, VISITOR_IP
    assert_not_includes stored, "Mozilla"
  end

  test "a failing country lookup still records the visit, without a country" do
    visit = Geocoder.stub(:search, ->(_ip) { raise "lookup database missing" }) { visit_page }

    assert_nil visit.country
    assert_equal "/dokkan/products", visit.landing_page
  end

  test "the visits table has no columns for personal data" do
    forbidden = %w[ip user_agent browser referrer referring_domain city region latitude longitude
                   utm_source utm_medium utm_term utm_content utm_campaign app_version os_version platform]

    assert_empty Ahoy::Visit.column_names & forbidden
  end
end
