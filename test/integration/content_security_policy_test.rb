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
end
