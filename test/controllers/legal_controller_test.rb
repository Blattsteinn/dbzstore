require "test_helper"

class LegalControllerTest < ActionDispatch::IntegrationTest
  # ---------------------------------------------------------------
  # GET /tos (terms)
  # ---------------------------------------------------------------

  test "terms page is publicly accessible" do
    get tos_url
    assert_response :ok
  end

  test "terms page renders the LegalPage template with numbered sections and contents" do
    get tos_url

    assert_select "h1", text: "Terms of Service"
    assert_select ".legal-switch a.is-active[href=?]", tos_path
    assert_select ".legal-toc a[href=?]", "#acceptance-of-terms", text: "Acceptance of Terms"
    assert_select "section#acceptance-of-terms h2", text: "1. Acceptance of Terms"
    assert_select ".legal-toc li", count: css_select("section h2").size
  end

  # ---------------------------------------------------------------
  # GET /privacy (privacy)
  # ---------------------------------------------------------------

  test "privacy page is publicly accessible" do
    get privacy_url
    assert_response :ok
  end

  test "privacy page renders the same template with its own document" do
    get privacy_url

    assert_select "h1", text: "Privacy Policy"
    assert_select ".legal-switch a.is-active[href=?]", privacy_path
    assert_select "section#consent h2", text: "1. Consent"
    assert_match /dokkanriftmanagement@tuta\.com/, response.body
  end
end
