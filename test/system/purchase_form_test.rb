require "application_system_test_case"
require "minitest/mock"

# The product page's purchase form, in a real browser: variant picker,
# discount code and checkout submit (variant_picker / discount / checkout_form controllers).
class PurchaseFormTest < ApplicationSystemTestCase
  setup do
    Game.find_or_create_by!(name: "dokkan") { |game| game.official_name = "DBZ Dokkan Battle" }
    @product = Product.create!(title: "Starter Account", game_name: "dokkan", visibility: "live",
                               deliverables: "static", payment_type: "single_payment")
    @android = Variant.create!(product: @product, title: "Android", price: 3999, stock: 2)
    @ios = Variant.create!(product: @product, title: "iOS", price: 4999, stock: 0)
    @discount = Discount.create!(code: "SAVE20", amount: 5, remaining: 5, percentage: 20)

    visit game_product_path("dokkan", @product)
  end

  SUMMARY_TITLE = ".hero-variant-summary [data-variant-picker-target=title]".freeze
  SUMMARY_PRICE = ".hero-variant-summary [data-variant-picker-target=price]".freeze

  def pick_variant(title)
    find(".hero-variant-summary").click
    find("label.hero-variant-option", text: title).click
  end

  def apply_code(code)
    find(".discount-input").set(code)
    click_button "Apply"
  end

  def hidden_code
    find(".hero-purchase-form input[name=code]", visible: :all).value
  end

  test "picking a variant shows its name and price in the closed picker" do
    assert_selector SUMMARY_TITLE, text: "Select variant"

    pick_variant "Android"

    assert_selector SUMMARY_TITLE, text: "Android"
    assert_selector SUMMARY_PRICE, text: /39\s*\.99/
    assert_no_selector "details.hero-variant-picker[open]"
  end

  test "a sold-out variant is shown but can't be picked" do
    find(".hero-variant-summary").click

    assert_selector "label.hero-variant-option.is-out-of-stock", text: /out of stock/i
    assert find("label.hero-variant-option.is-out-of-stock input[type=radio]", visible: :all).disabled?
  end

  test "a valid code discounts the shown price and is locked in" do
    pick_variant "Android"
    apply_code "SAVE20"

    assert_selector ".discount-status.success", text: "Code activated. 20% off applied."
    assert_selector SUMMARY_PRICE, text: /31\s*\.99/
    assert_equal "SAVE20", hidden_code
    assert find(".discount-input", visible: :all).disabled?
  end

  test "an unknown code shows an error and leaves the price alone" do
    pick_variant "Android"
    apply_code "NOPE"

    assert_selector ".discount-status.error", text: "Invalid code"
    assert_selector SUMMARY_PRICE, text: /39\s*\.99/
    assert_equal "none", hidden_code
    assert_not find(".discount-input").disabled?
  end

  test "buying with a code creates a discounted order and sends the customer on to payment" do
    captured = nil
    # Stands in for Stripe: the "payment page" is our own delivery page.
    fake_session = Struct.new(:id, :url).new("cs_system_test", "/instructions")

    pick_variant "Android"
    apply_code "SAVE20"
    assert_selector ".discount-status.success"

    Stripe::Checkout::Session.stub :create, ->(params) { captured = params; fake_session } do
      fill_in "Email (required)", with: "buyer@example.com"
      click_button "Buy now"

      assert_current_path "/instructions"
    end

    order = Order.order(:id).last
    assert_equal "buyer@example.com", order.email
    assert_equal "pending", order.status
    assert_equal "cs_system_test", order.stripe_session_id
    assert_equal @discount, order.discount
    assert_equal [@android.id, 3199], [order.order_items.first.variant_id, order.order_items.first.price]
    assert_equal 3199, captured[:line_items].first[:price_data][:unit_amount]
    assert_equal 4, @discount.reload.remaining
  end

  test "the form is not sent without a variant" do
    Stripe::Checkout::Session.stub :create, ->(_params) { flunk "Stripe must not be called" } do
      fill_in "Email (required)", with: "buyer@example.com"
      click_button "Buy now"

      assert_no_selector "#stripe-loading-overlay", visible: :visible
      assert_current_path game_product_path("dokkan", @product)
    end
    assert_equal 0, Order.count
  end

  test "a product on sale shows and charges the sale price, and refuses a code" do
    @product.update!(sale_percentage: 25)
    visit game_product_path("dokkan", @product)
    pick_variant "Android"
    apply_code "SAVE20"

    assert_selector ".discount-status.error", text: "Discount codes can't be used on products on sale."
    assert_selector SUMMARY_PRICE, text: /29\s*\.99/
    assert_equal "none", hidden_code

    Stripe::Checkout::Session.stub :create, ->(_params) { Struct.new(:id, :url).new("cs_sale", "/instructions") } do
      fill_in "Email (required)", with: "buyer@example.com"
      click_button "Buy now"
      assert_current_path "/instructions"
    end
    assert_equal 2999, Order.last.total
    assert_equal 5, @discount.reload.remaining
  end
end
