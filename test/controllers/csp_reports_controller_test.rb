require "test_helper"
require "minitest/mock"

# Acceptance (204), "stores nothing" and the throttle are covered in
# test/integration/content_security_policy_test.rb and rack_attack_test.rb;
# this file covers what ends up in the log.
class CspReportsControllerTest < ActionDispatch::IntegrationTest
  HEADERS = { "CONTENT_TYPE" => "application/csp-report" }.freeze

  # Posts a report and returns the "CSP violation" log lines it produced.
  def logged_for(body)
    lines = []
    capture = ->(message = nil, &block) { lines << (message || block&.call).to_s }

    Rails.logger.stub :warn, capture do
      post "/csp-reports", params: body, headers: HEADERS
    end
    assert_response :no_content
    lines.grep(/CSP violation/)
  end

  test "a report is logged with its known fields only" do
    lines = logged_for({ "csp-report" => {
      "document-uri" => "https://accountrift.com/dokkan/products",
      "violated-directive" => "script-src",
      "blocked-uri" => "https://evil.example/x.js",
      "line-number" => 12,
      "script-sample" => "SECRET-SAMPLE",
      "original-policy" => "default-src 'self'"
    } }.to_json)

    assert_equal 1, lines.size
    assert_includes lines.first, "https://accountrift.com/dokkan/products"
    assert_includes lines.first, "script-src"
    assert_includes lines.first, "https://evil.example/x.js"
    assert_includes lines.first, '"line-number":"12"'
    assert_not_includes lines.first, "SECRET-SAMPLE"
    assert_not_includes lines.first, "original-policy"
  end

  test "a report without the csp-report wrapper is logged too" do
    lines = logged_for({ "blocked-uri" => "https://evil.example/x.js" }.to_json)

    assert_equal 1, lines.size
    assert_includes lines.first, "https://evil.example/x.js"
  end

  test "long values are cut to 300 characters" do
    lines = logged_for({ "csp-report" => { "blocked-uri" => "x" * 500 } }.to_json)

    assert_includes lines.first, "x" * 297
    assert_not_includes lines.first, "x" * 301
  end

  test "JSON that is not an object is accepted and not logged" do
    assert_empty logged_for("[1, 2, 3]")
    assert_empty logged_for('"just a string"')
  end

  test "a body that isn't JSON, is empty or is too large is accepted and not logged" do
    assert_empty logged_for("not json")
    assert_empty logged_for("")
    assert_empty logged_for({ "csp-report" => { "blocked-uri" => "x" * 10_000 } }.to_json)
  end

  test "there is no page to GET" do
    get "/csp-reports"

    assert_response :not_found
  end
end
