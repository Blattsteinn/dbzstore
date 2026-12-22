require "test_helper"

class InstructionsControllerTest < ActionDispatch::IntegrationTest
  # ---------------------------------------------------------------
  # GET /instructions (instructions)
  # ---------------------------------------------------------------

  test "instructions page is publicly accessible" do
    get instructions_url
    assert_response :ok
  end

  test "instructions page renders the delivery instructions and contact details" do
    get instructions_url

    assert_response :ok
    assert_match /Account delivery instructions/, response.body
    assert_match /@dokkanarnis/, response.body
    assert_match /dokkanriftmanagement@tuta\.com/, response.body
  end

  test "instructions page renders the chosen language via ?locale" do
    get instructions_url(locale: "de")

    assert_response :ok
    assert_select "#delivery-page[lang=de] h1", text: "Anweisungen zur Kontobereitstellung"
    assert_select ".delivery-lang-menu a.is-active", text: "Deutsch"
    assert_select ".delivery-step", count: 3
  end

  test "instructions page falls back to English for an unknown locale" do
    get instructions_url(locale: "xx")

    assert_response :ok
    assert_select "#delivery-page[lang=en] h1", text: "Account delivery instructions"
  end
end
