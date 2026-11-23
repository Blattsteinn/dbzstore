require "application_system_test_case"

# Storefront JavaScript outside the purchase form: site nav, tier filter chips,
# image gallery + lightbox and the description language switcher
# (nav / tier_filter / product_view / language_switcher controllers).
class StorefrontTest < ApplicationSystemTestCase
  setup do
    Game.find_or_create_by!(name: "dokkan") { |game| game.official_name = "DBZ Dokkan Battle" }
    Game.find_or_create_by!(name: "legends") { |game| game.official_name = "Dragon Ball Legends" }
    @common = make_product("Starter Account", "common")
    @epic   = make_product("Whale Account", "epic")
  end

  def make_product(title, tier)
    product = Product.create!(title: title, tier: tier, game_name: "dokkan", visibility: "live",
                              deliverables: "static", payment_type: "single_payment")
    Variant.create!(product: product, title: "Android", price: 3999, stock: 2)
    product
  end

  def add_image(product)
    image = ProductImage.new(product: product)
    image.image.attach(io: File.open(file_fixture("game.png")), filename: "game.png", content_type: "image/png")
    image.save!
  end

  # --- Site nav ---

  test "the games dropdown opens, and closes on Escape or an outside click" do
    visit root_path
    trigger = find(".nav-dropdown-trigger")

    trigger.click
    assert_selector ".nav-dropdown.is-open"
    assert_equal "true", trigger["aria-expanded"]
    assert_selector ".nav-dropdown-item", text: "Dragon Ball Legends"

    send_keys :escape
    assert_no_selector ".nav-dropdown.is-open"
    assert_equal "false", trigger["aria-expanded"]

    trigger.click
    assert_selector ".nav-dropdown.is-open"
    find("main").click
    assert_no_selector ".nav-dropdown.is-open"
  end

  test "the dropdown leads to a game's products" do
    visit root_path

    find(".nav-dropdown-trigger").click
    find(".nav-dropdown-item", text: "DBZ Dokkan Battle").click

    assert_current_path game_products_path("dokkan")
    assert_selector "a.product-box", count: 2
  end

  test "on a phone the hamburger opens and closes the menu" do
    resize_to(390, 800)
    visit root_path
    toggle = find(".nav-toggle")

    assert_no_selector "#site-nav-links.is-open"
    toggle.click
    assert_selector "#site-nav-links.is-open"
    assert_equal "true", toggle["aria-expanded"]

    toggle.click
    assert_no_selector "#site-nav-links.is-open"
    assert_equal "false", toggle["aria-expanded"]
  end

  # --- Tier filter ---

  test "tier chips filter the cards without reloading the page" do
    visit game_products_path("dokkan")
    page.execute_script("window.__sameDocument = true")

    assert_selector "a.product-box", count: 2
    assert_selector "[data-tier-filter-target=count]", text: "2 accounts"

    find(".ev-chip", text: "Epic").click
    assert_selector "a.product-box", count: 1
    assert_selector "a.product-box", text: "Whale Account"
    assert_selector "[data-tier-filter-target=heading]", text: "Epic accounts"
    assert_selector "[data-tier-filter-target=count]", text: "1 account"
    assert_selector ".ev-chip.is-active[aria-current=page]", text: "Epic"
    assert_includes current_url, "tier=epic"

    find(".ev-chip", text: "All").click
    assert_selector "a.product-box", count: 2
    assert_selector "[data-tier-filter-target=heading]", text: "All accounts"
    assert_not_includes current_url, "tier="

    assert page.evaluate_script("window.__sameDocument"), "the page was reloaded"
  end

  test "the tier chips hide whole tier groups" do
    visit game_products_path("dokkan")

    assert_selector ".gp-group", count: 2
    find(".ev-chip", text: "Common").click
    assert_selector ".gp-group", count: 1
    assert_selector ".gp-group--common a.product-box", text: "Starter Account"

    find(".ev-chip", text: "All").click
    assert_selector ".gp-group", count: 2
  end

  test "the Legends festival countdown ticks every second" do
    Product.create!(title: "Legends Account", game_name: "legends", visibility: "live",
                    deliverables: "static", payment_type: "single_payment")
    skip "Legends Festival 2026 is over" unless Festival.active_for("legends")

    visit game_products_path("legends")
    seconds = find(".gp-festival [data-countdown-target=seconds]")
    first = seconds.text

    assert_selector ".gp-festival [data-countdown-target=seconds]", text: /\A\d\d\z/
    assert_no_selector ".gp-festival [data-countdown-target=seconds]", text: first, wait: 3
    assert_selector ".gp-festival-dates", text: "End: 2027/1/30 15:00 (JST)"
  end

  test "a tier link opens already filtered" do
    visit game_products_path("dokkan", tier: "common")

    assert_selector "a.product-box", count: 1
    assert_selector "a.product-box", text: "Starter Account"
    assert_selector ".ev-chip.is-active", text: "Common"
  end

  # --- Gallery + lightbox ---

  test "the gallery steps through the images with arrows and thumbnails" do
    3.times { add_image(@common) }
    visit game_product_path("dokkan", @common)
    counter = "[data-product-view-target=imageCounter]"

    assert_selector "#product-image-container img", count: 1
    assert_selector counter, text: "1 / 3"

    find(".carousel-next").click
    assert_selector counter, text: "2 / 3"
    assert_selector ".carousel-thumb.active[data-index='1']"

    find(".carousel-prev").click
    find(".carousel-prev").click
    assert_selector counter, text: "3 / 3"

    find(".carousel-thumb[data-index='0']").click
    assert_selector counter, text: "1 / 3"
    assert_selector "#product-image-container img", count: 1
  end

  test "clicking an image opens the lightbox, which closes with Escape, the button or Back" do
    2.times { add_image(@common) }
    visit game_product_path("dokkan", @common)
    image = "#product-image-container img"

    find(image).click
    assert_selector "#image-lightbox .lightbox-counter", text: "1 / 2"
    find(".lightbox-next").click
    assert_selector "#image-lightbox .lightbox-counter", text: "2 / 2"
    send_keys :left
    assert_selector "#image-lightbox .lightbox-counter", text: "1 / 2"
    find_all(".lightbox-dot").last.click
    assert_selector "#image-lightbox .lightbox-counter", text: "2 / 2"
    send_keys :escape
    assert_no_selector "#image-lightbox"

    find(image).click
    find(".lightbox-close").click
    assert_no_selector "#image-lightbox"

    # The phone's Back button closes the lightbox and stays on the product page.
    find(image).click
    assert_selector "#image-lightbox"
    page.go_back
    assert_no_selector "#image-lightbox"
    assert_current_path game_product_path("dokkan", @common)
    assert_selector "h1", text: /Starter Account/i # uppercased by CSS
  end

  test "a single image has no carousel controls" do
    add_image(@common)
    visit game_product_path("dokkan", @common)

    assert_selector "#product-image-container img", count: 1
    assert_no_selector ".carousel-next"

    find("#product-image-container img").click
    assert_selector "#image-lightbox"
    assert_no_selector ".lightbox-next"
  end

  # --- Description language ---

  test "the description switches language" do
    english = Language.create!(name: "en", full_name: "English")
    german  = Language.create!(name: "de", full_name: "Deutsch")
    LocalizedDescription.create!(product: @common, language: english, description: "English description")
    LocalizedDescription.create!(product: @common, language: german, description: "Deutsche Beschreibung")
    visit game_product_path("dokkan", @common)

    assert_selector ".lang-label", text: "EN"
    assert_text "English description"
    assert_no_text "Deutsche Beschreibung"

    find(".lang-switcher").click
    assert_selector ".lang-dropdown--open"
    find(".lang-option", text: "Deutsch").click

    assert_selector ".lang-label", text: "DE"
    assert_text "Deutsche Beschreibung"
    assert_no_text "English description"
    assert_no_selector ".lang-dropdown--open"
    assert_selector ".lang-option--active", text: "Deutsch", visible: :all

    # An outside click closes the open menu.
    find(".lang-switcher").click
    assert_selector ".lang-dropdown--open"
    find(".pp-banner").click
    assert_no_selector ".lang-dropdown--open"
  end
end
