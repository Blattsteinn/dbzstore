require "test_helper"

class ContentSecurityPolicyTest < ActionDispatch::IntegrationTest
  def csp_nonce
    response.headers["Content-Security-Policy"][/'nonce-([^']+)'/, 1]
  end

  test "scripts are limited to our own origin" do
    get faqs_path

    script_src = response.headers["Content-Security-Policy"][/script-src [^;]*/]
    assert_includes script_src, "'self'"
    assert_not_includes script_src, "https:"
  end

  test "the nonce is present on a first visit and matches the page's csp-nonce meta tag" do
    get faqs_path

    assert csp_nonce.present?
    assert_select "meta[name=csp-nonce][content=?]", csp_nonce
  end

  test "each request gets a fresh nonce" do
    get faqs_path
    first = csp_nonce
    get faqs_path

    assert_not_equal first, csp_nonce
  end

  test "the policy locks down base-uri, framing, form targets and the default source" do
    get faqs_path
    csp = response.headers["Content-Security-Policy"]

    assert_match(/default-src 'self'(;|\z)/, csp)
    assert_match(/base-uri 'self'(;|\z)/, csp)
    assert_match(/frame-ancestors 'none'(;|\z)/, csp)
    assert_match(%r{form-action 'self' https://checkout\.stripe\.com(;|\z)}, csp)
    assert_match(%r{report-uri /csp-reports(;|\z)}, csp)
  end

  test "a violation report is accepted and nothing is stored" do
    report = { "csp-report" => { "document-uri" => "https://accountrift.com/", "violated-directive" => "script-src" } }

    assert_no_difference ["Ahoy::Visit.count", "Ahoy::Event.count"] do
      post "/csp-reports", params: report.to_json, headers: { "CONTENT_TYPE" => "application/csp-report" }
    end
    assert_response :no_content
  end

  test "a malformed violation report does not raise" do
    post "/csp-reports", params: "not json", headers: { "CONTENT_TYPE" => "application/csp-report" }

    assert_response :no_content
  end
end
