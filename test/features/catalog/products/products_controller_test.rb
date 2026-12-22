require "test_helper"
require "base64"
require "stringio"

class ProductsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  # Ahoy's bot detection (DeviceDetector) flags the default "Rails Testing"
  # user agent as a bot (no device type/OS), which silently drops tracking.
  BROWSER_UA = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

  # 1×1 transparent PNG — enough for ActiveStorage + vips variant processing.
  PNG_1PX = Base64.decode64("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==")

  setup do
    Game.find_or_create_by!(name: "dokkan") { |game| game.official_name = "DBZ Dokkan Battle" }
    @product = Product.create!(
      title: "Test Product",
      deliverables: "static",
      payment_type: "single_payment",
      visibility: "live",
      game_name: "dokkan"
    )
  end

  def attach_image(product)
    pi = ProductImage.new(product: product)
    pi.image.attach(io: StringIO.new(PNG_1PX), filename: "image.png", content_type: "image/png")
    pi.save!
    pi
  end

  test "index renders live products and tracks an Ahoy event" do
    assert_difference "Ahoy::Event.count", 1 do
      get game_products_url("dokkan"), headers: { "User-Agent" => BROWSER_UA }
    end

    assert_response :ok
    assert_select "a.product-box", 1
  end

  test "index cards and roster slots carry the tier only as a class, without a badge" do
    Product.create!(title: "Epic Product", visibility: "live", game_name: "dokkan",
                    deliverables: "static", payment_type: "stripe", tier: "epic")

    get game_products_url("dokkan"), headers: { "User-Agent" => BROWSER_UA }

    assert_response :ok
    assert_select "a.product-box.ev-card--epic", 1
    assert_select "a.product-box.ev-card--common", 1
    assert_select "#product-index-page .ev-rarity", 0
  end

  test "every card gets the gold BUY button regardless of tier" do
    epic = Product.create!(title: "Epic Product", visibility: "live", game_name: "dokkan",
                           deliverables: "static", payment_type: "stripe", tier: "epic")
    # A card without stock says "Sold out" instead of BUY.
    [epic, @product].each { |product| Variant.create!(product: product, title: "Basic", price: 1000, stock: 1) }

    get game_products_url("dokkan"), headers: { "User-Agent" => BROWSER_UA }

    assert_select "a.product-box.ev-card--epic .ev-btn--primary", 1
    assert_select "a.product-box.ev-card--common .ev-btn--primary", 1
  end

  test "index filters products by tier" do
    Product.create!(title: "Rare Product", visibility: "live", game_name: "dokkan",
                    deliverables: "static", payment_type: "stripe", tier: "rare")

    get game_products_url("dokkan", tier: "rare"), headers: { "User-Agent" => BROWSER_UA }

    assert_response :ok
    # Every card is rendered so the chips can filter client-side; off-tier ones are hidden
    assert_select "a.product-box", 2
    assert_select "a.product-box:not([hidden])", 1
    assert_select "a.product-box:not([hidden]) .ev-card-title", text: "Rare Product"
    assert_select "a.product-box[data-tier=rare]", 1
    assert_select ".ev-filters .ev-chip.is-active", text: /Rare/
    assert_select ".ev-filters .ev-chip[data-action='tier-filter#select']", 3
  end

  test "index groups the cards by tier, highest first, and hides off-tier groups" do
    Variant.create!(product: @product, title: "Base", price: 999, stock: 1)
    epic = Product.create!(title: "Epic Product", game_name: "dokkan", visibility: "live",
                           deliverables: "static", payment_type: "stripe", tier: "epic")
    Variant.create!(product: epic, title: "Base", price: 4999, stock: 1)

    get game_products_url("dokkan"), headers: { "User-Agent" => BROWSER_UA }

    assert_response :ok
    assert_select ".gp-group[data-tier-filter-target=group]", 2
    assert_select ".gp-group:first-child[data-tier=epic] h3", text: "Epic"
    assert_select ".gp-group--common a.product-box .ev-card-title", text: "Test Product"
    assert_select ".gp-group[hidden]", 0

    get game_products_url("dokkan", tier: "epic"), headers: { "User-Agent" => BROWSER_UA }

    assert_select ".gp-group[data-tier=common][hidden]", 1
    assert_select ".gp-group[data-tier=epic]:not([hidden])", 1
  end

  test "index hero has a tier bar for every tier and a roster of buyable accounts" do
    Variant.create!(product: @product, title: "Base", price: 999, stock: 0)
    epic = Product.create!(title: "Epic Product", game_name: "dokkan", visibility: "live",
                           deliverables: "static", payment_type: "stripe", tier: "epic")
    Variant.create!(product: epic, title: "Base", price: 4999, stock: 1)

    get game_products_url("dokkan", tier: "epic"), headers: { "User-Agent" => BROWSER_UA }

    assert_select ".gp-tierbar a.gp-tier[data-action='tier-filter#select']", 4
    assert_select ".gp-tierbar a.gp-tier--all b", text: "2"
    assert_select ".gp-tierbar a.gp-tier--rare b", text: "0"
    assert_select ".gp-tierbar a.gp-tier--epic.is-active[aria-current=page]"
    # Sold-out accounts stay out of the roster and get the stamp on their card.
    assert_select ".gp-roster a.gp-slot", 1
    assert_select ".gp-roster a.gp-slot b", text: "Epic Product"
    assert_select "a.product-box.is-sold-out .gp-sold-stamp", text: "Sold out"
    assert_select ".gp-hero p", text: /1 available right now/
  end

  test "index roster uses the game's slots and their art, skipping slots whose account isn't live" do
    Variant.create!(product: @product, title: "Base", price: 999, stock: 0) # sold out, but chosen by the admin
    hidden = Product.create!(title: "Hidden Product", game_name: "dokkan", visibility: "hidden",
                             deliverables: "static", payment_type: "stripe")
    game = Game.find_by!(name: "dokkan")
    slot = RosterSlot.create!(game: game, position: 2, product: @product,
                              art: fixture_file_upload("game.png", "image/png"),
                              crop_x: 0, crop_y: 0, crop_w: 0.5, crop_h: 1)
    RosterSlot.create!(game: game, position: 1, product: hidden)
    RosterSlot.create!(game: game, position: 3) # nothing set: skipped

    get game_products_url("dokkan"), headers: { "User-Agent" => BROWSER_UA }

    assert_response :ok
    assert_select ".gp-roster .gp-slot", 1
    assert_select ".gp-roster a.gp-slot", 1
    assert_select ".gp-roster a.gp-slot[href=?] b", game_product_path("dokkan", @product), text: "Test Product"
    assert_select ".gp-roster img.gp-slot-art[src*='#{slot.art.blob.filename.base}']"
  end

  test "index roster shows an art-only slot as a plain picture" do
    RosterSlot.create!(game: Game.find_by!(name: "dokkan"), position: 1,
                       art: fixture_file_upload("game.png", "image/png"))

    get game_products_url("dokkan"), headers: { "User-Agent" => BROWSER_UA }

    assert_response :ok
    assert_select ".gp-roster div.gp-slot.gp-slot--art[aria-hidden=true] img.gp-slot-art", 1
    assert_select ".gp-roster a.gp-slot", 0
    assert_select ".gp-roster .gp-slot-name", 0
  end

  test "the Legends page shows the festival heading and countdown while the festival runs" do
    Game.create!(name: "legends", official_name: "Dragon Ball Legends")
    Product.create!(title: "Legends Account", game_name: "legends", visibility: "live",
                    deliverables: "static", payment_type: "stripe")

    travel_to Time.find_zone("Asia/Tokyo").parse("2026-11-23 22:11:19") do
      get game_products_url("legends"), headers: { "User-Agent" => BROWSER_UA }

      assert_response :ok
      assert_select "#accounts-heading", text: "Festival-ready accounts"
      assert_select "#accounts-heading + p", text: "Delivered by email, usually within minutes, so you can summon tonight."
      assert_select "[data-tier-filter-target=heading]", 0
      assert_select ".gp-hero .gp-festival[role=timer][data-countdown-ends-at-value]", 1
      assert_select ".gp-festival-label", text: /Legends Festival 2026 ends in/
      assert_select ".gp-festival [data-countdown-target=days]", text: "67"
      # "Ends in 67d 16h 48m 41s"
      assert_select ".gp-festival [data-countdown-target=hours]", text: "16"
      assert_select ".gp-festival [data-countdown-target=minutes]", text: "48"
      assert_select ".gp-festival [data-countdown-target=seconds]", text: "41"
      assert_select ".gp-festival-dates", text: "Start: 2026/11/21 12:00 (JST) ~ End: 2027/1/30 15:00 (JST)"
    end

    travel_to Time.find_zone("Asia/Tokyo").parse("2027-01-30 15:00") do
      get game_products_url("legends"), headers: { "User-Agent" => BROWSER_UA }

      assert_select ".gp-festival", 0
      assert_select "#accounts-heading", text: "All accounts"
    end
  end

  test "other games get no festival" do
    get game_products_url("dokkan"), headers: { "User-Agent" => BROWSER_UA }

    assert_select ".gp-festival", 0
    assert_select "#accounts-heading[data-tier-filter-target=heading]", text: "All accounts"
  end

  test "an unknown tier filter shows every product" do
    Product.create!(title: "Rare Product", visibility: "live", game_name: "dokkan",
                    deliverables: "static", payment_type: "stripe", tier: "rare")

    get game_products_url("dokkan", tier: "legendary"), headers: { "User-Agent" => BROWSER_UA }

    assert_response :ok
    assert_select "a.product-box:not([hidden])", 2
  end

  test "index cards show the product's tags as stat chips" do
    game = Game.find_by!(name: "dokkan")
    @product.tags << Tag.create!(game: game, name: "14,000 stones")
    @product.tags << Tag.create!(game: game, name: "10 LRs")

    get game_products_url("dokkan"), headers: { "User-Agent" => BROWSER_UA }

    assert_select "a.product-box .ev-stat", 2
    assert_select "a.product-box .ev-stat.ev-stat--stone b", text: "14,000"
    assert_select "a.product-box .ev-stat:not(.ev-stat--stone) b", text: "10"
  end

  test "tags without a leading count render as label text, not a number" do
    @product.tags << Tag.create!(game: Game.find_by!(name: "dokkan"), name: "Global account")

    get game_products_url("dokkan"), headers: { "User-Agent" => BROWSER_UA }

    assert_select "a.product-box .ev-stat span", text: "Global account"
    assert_select "a.product-box .ev-stat b", 0
  end

  test "index shows the lowest variant price with a from label when prices differ" do
    @product.variants.create!(title: "iOS", price: 4499, stock: 1)
    @product.variants.create!(title: "Android", price: 3999, stock: 1)

    get game_products_url("dokkan"), headers: { "User-Agent" => BROWSER_UA }

    assert_select "a.product-box .ev-price small", text: "from"
    assert_select "a.product-box .ev-price .ev-amount", text: "€39.99"
  end

  test "products default to the common tier and reject unknown tiers" do
    assert_equal "common", @product.tier

    @product.tier = "legendary"
    assert_not @product.valid?
  end

  test "storefront pages ship only storefront CSS and self-hosted fonts" do
    get game_products_url("dokkan"), headers: { "User-Agent" => BROWSER_UA }

    assert_response :ok
    assert_match %r{/assets/nav[^"']*\.css}, response.body
    assert_match %r{/assets/fonts[^"']*\.css}, response.body
    refute_match %r{/assets/dashboard[^"']*\.css}, response.body
    refute_match %r{fonts\.googleapis\.com|fonts\.gstatic\.com}, response.body
    assert_match %r{rel="preload"[^>]*inter[^>]*\.woff2}, response.body
  end

  test "show page gallery ships responsive srcset" do
    attach_image(@product)

    get game_product_url("dokkan", @product), headers: { "User-Agent" => BROWSER_UA }

    assert_response :ok
    assert_match %r{srcset="[^"]*600w, [^"]*1200w"}, response.body
  end

  test "index cards ship a 600w/1200w srcset" do
    attach_image(@product).image.analyze # Active Storage does this in a job after upload

    get game_products_url("dokkan"), headers: { "User-Agent" => BROWSER_UA }

    assert_response :ok
    assert_select ".ev-card-art img[srcset*='600w'][srcset*='1200w'][sizes]"
    # Shown whole at its own aspect ratio; width/height from the original reserve the space.
    assert_select ".ev-card-art.gp-card-art--photo img.ev-art-img[width][height]", 1
  end

  test "product image variants are webp with metadata stripped" do
    pi = attach_image(@product)

    [pi.thumbnail, pi.display, pi.hero].each do |variant|
      assert_equal "webp", variant.variation.format.to_s
      assert_equal true, variant.variation.transformations.dig(:saver, :strip)
    end
  end

  test "editor accepts webp uploads and rejects non-images" do
    sign_in User.create!(email: "admin@example.com", password: "password", admin: true)

    get edit_product_url(@product)
    assert_select "input[type=file][accept*='image/webp']"

    patch product_url(@product), params: { product: { product_images_attributes: {
      "0" => { image: fixture_file_upload("not_an_image.txt", "text/plain"), priority: 1 }
    } } }

    assert_response :unprocessable_entity
    assert_match /must be a PNG, JPEG, WebP or GIF/, flash[:fail_edit]
    assert_equal 0, @product.product_images.count
  end

  test "show renders the carousel when a product has multiple images" do
    2.times { attach_image(@product) }

    get game_product_url("dokkan", @product), headers: { "User-Agent" => BROWSER_UA }

    assert_response :ok
    assert_match %r{carousel-counter[^>]*>1 / 2}, response.body
    assert_select ".carousel-thumb[data-product-view-target=dot]", 2
  end

  test "show renders live product and tracks a product view event" do
    assert_difference "Ahoy::Event.count", 1 do
      get game_product_url("dokkan", @product), headers: { "User-Agent" => BROWSER_UA }
    end

    assert_response :ok

    event = Ahoy::Event.last
    assert_equal "Viewed product", event.name
    assert_equal @product.id, event.properties["product"]
    assert_equal @product.title, event.properties["title"]
    assert_equal @product.game_name, event.properties["game"]
  end

  test "show renders variant radios named for checkout without selecting one initially" do
    available = Variant.create!(product: @product, title: "Available", price: 1000, stock: 2)
    sold_out = Variant.create!(product: @product, title: "Sold out", price: 2000, stock: 0)

    get game_product_url("dokkan", @product), headers: { "User-Agent" => BROWSER_UA }

    assert_response :ok
    assert_select "form.hero-purchase-form input[type=radio][name=variant_id][value='#{available.id}'][required]"
    assert_select "form.hero-purchase-form input[type=radio][name=variant_id][value='#{available.id}']:not([checked])"
    assert_select "form.hero-purchase-form input[type=radio][name=variant_id][value='#{sold_out.id}'][disabled]"
    assert_select "form.hero-purchase-form .hero-variant-summary [data-variant-picker-target=title]", text: "Select variant"
  end

  test "show banner shows stock status and a full-screen button for the hero image" do
    Variant.create!(product: @product, title: "Base", price: 999, stock: 0)

    get game_product_url("dokkan", @product), headers: { "User-Agent" => BROWSER_UA }

    assert_select ".pp-banner .pp-status.is-out", text: "Sold out"
    assert_select ".pp-zoom", 0

    @product.variants.first.update!(stock: 1)
    attach_image(@product)
    get game_product_url("dokkan", @product), headers: { "User-Agent" => BROWSER_UA }

    assert_select ".pp-banner .pp-status:not(.is-out)", text: "In stock"
    assert_select ".pp-banner .pp-zoom[data-action='product-view#openLightbox']", 1
  end

  test "show renders the tier badge and tag chips in the banner" do
    @product.update!(tier: "rare")
    @product.tags << Tag.create!(game: Game.find_by!(name: "dokkan"), name: "10 LRs")

    get game_product_url("dokkan", @product), headers: { "User-Agent" => BROWSER_UA }

    assert_response :ok
    assert_select ".pp-banner .ev-rarity", 0 # no tier badge on the product page
    assert_select ".pp-banner .ev-stat b", text: "10"
    assert_select "h1", 1
  end

  test "show renders description headings demoted one level, as spec-sheet rows" do
    @product.localized_descriptions.create!(language: Language.find_or_create_by!(name: "en", full_name: "English"),
                                            description: "# Account includes\n- 14,000 stones\n\n**Cards:**\n\n- LR Goku")

    get game_product_url("dokkan", @product), headers: { "User-Agent" => BROWSER_UA }

    assert_select "#en.hero-desc-body h2", text: "Account includes"
    assert_select "#en.hero-desc-body h2 + ul li", text: "14,000 stones"
    assert_select "#en.hero-desc-body p.md-h strong", text: "Cards:"
    assert_select "#en.hero-desc-body li", text: "LR Goku"
    assert_no_match %r{<hh\d}, response.body
  end

  test "admin can set a product's tier from the editor" do
    sign_in User.create!(email: "admin@example.com", password: "password", admin: true)

    get edit_product_url(@product)
    assert_select "select[name='product[tier]'] option[value=epic]"

    patch product_url(@product), params: { product: { tier: "epic" } }

    assert_redirected_to dashboard_products_path
    assert_equal "epic", @product.reload.tier
  end

  test "a hidden product is a 404 and records no view" do
    @product.update!(visibility: "hidden")

    assert_no_difference "Ahoy::Event.count" do
      get game_product_url("dokkan", @product), headers: { "User-Agent" => BROWSER_UA }
    end

    assert_response :not_found
  end

  test "a product under another game's URL is a 404" do
    Game.find_or_create_by!(name: "legends") { |game| game.official_name = "DB Legends" }

    get game_product_url("legends", @product)

    assert_response :not_found
  end

  test "there is no game-less storefront route" do
    assert_raises(ActionController::RoutingError) do
      Rails.application.routes.recognize_path("/products")
    end
  end

  test "admin can duplicate a product into the editor" do
    sign_in User.create!(email: "admin@example.com", password: "password", admin: true)
    @product.variants.create!(title: "V", price: 500, stock: 2)

    assert_difference "Product.count", 1 do
      post duplicate_product_url(@product)
    end

    copy = Product.order(:id).last
    assert_redirected_to edit_product_path(copy)
    assert_equal "Test Product Copy", copy.title
    assert_equal 1, copy.variants.count
  end

  test "update_priorities saves the new order and returns to the game's list" do
    sign_in User.create!(email: "admin@example.com", password: "password", admin: true)

    patch update_priorities_products_url, params: { game_name: "dokkan", priorities: { @product.id => 7 } }

    assert_redirected_to dashboard_products_path(game_name: "dokkan")
    assert_equal "Product order updated.", flash[:notice]
    assert_equal 7, @product.reload.priority
  end

  test "admin dashboard ships dashboard.css" do
    admin = User.create!(email: "admin@example.com", password: "password", admin: true)
    sign_in admin

    get dashboard_url

    assert_response :ok
    assert_match %r{/assets/dashboard[^"']*\.css}, response.body
  end
  # ---------------------------------------------------------------
  # Admin: new / create / destroy / reorder
  # ---------------------------------------------------------------

  def sign_in_admin
    sign_in User.create!(email: "admin@example.com", password: "password", admin: true)
  end

  test "product admin actions are closed to visitors and non-admins" do
    get new_product_url
    assert_redirected_to new_user_session_path

    assert_no_difference "Product.count" do
      post products_url, params: { product: { title: "X", visibility: "live", payment_type: "stripe", deliverables: "static", game_name: "dokkan" } }
      delete product_url(@product)
    end
    assert_redirected_to new_user_session_path

    sign_in User.create!(email: "user@example.com", password: "password")
    get edit_product_url(@product)
    assert_redirected_to root_path
    assert_no_difference "Product.count" do
      delete product_url(@product)
    end
    assert_redirected_to root_path
  end

  test "admin can open the new product form" do
    sign_in_admin

    get new_product_url

    assert_response :ok
    assert_select "form[action=?]", products_path
  end

  test "admin creates a product and lands in its editor" do
    sign_in_admin

    assert_difference "Product.count", 1 do
      post products_url, params: { product: { title: "Fresh account", visibility: "hidden", payment_type: "stripe",
                                              deliverables: "serial", game_name: "dokkan", tier: "rare" } }
    end

    product = Product.order(:id).last
    assert_redirected_to edit_product_path(product)
    assert_equal ["Fresh account", "hidden", "serial", "rare"], [product.title, product.visibility, product.deliverables, product.tier]

    follow_redirect!
    assert_response :ok
  end

  test "creating a product without a title re-renders the form" do
    sign_in_admin

    assert_no_difference "Product.count" do
      post products_url, params: { product: { title: "", visibility: "live", payment_type: "stripe",
                                              deliverables: "static", game_name: "dokkan" } }
    end

    assert_response :unprocessable_entity
    assert_select "form[action=?]", products_path
  end

  test "an update that fails validation re-renders the editor" do
    sign_in_admin

    patch product_url(@product), params: { product: { title: "" } }

    assert_response :unprocessable_entity
    assert_equal "Test Product", @product.reload.title
  end

  test "admin deletes a product and its orders keep their items" do
    sign_in_admin
    variant = @product.variants.create!(title: "V", price: 500, stock: 2)
    order = Order.create!(email: "buyer@example.com", status: "paid")
    item = order.order_items.create!(product: @product, variant: variant, quantity: 1, price: 500)

    assert_difference "Product.count", -1 do
      delete product_url(@product)
    end

    assert_redirected_to dashboard_products_path
    assert_includes flash[:notice], "Test Product"
    assert_equal [nil, nil, 500], item.reload.values_at(:product_id, :variant_id, :price)

    # The order page and the orders list still render without the product.
    get dashboard_order_url(order)
    assert_response :ok
    get dashboard_orders_url
    assert_response :ok
  end

  test "update_priorities with nothing changed says so and goes back" do
    sign_in_admin
    @product.update!(priority: 3)

    patch update_priorities_products_url, params: { priorities: { @product.id => 3 } }

    assert_redirected_to dashboard_products_path
    assert_equal "No order changes to save.", flash[:notice]
  end
end
