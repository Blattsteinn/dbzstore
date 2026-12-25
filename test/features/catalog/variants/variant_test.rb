require "test_helper"

class VariantTest < ActiveSupport::TestCase
  setup do
    @product = Product.create!(title: "Key", game_name: "dokkan", visibility: "live",
                               deliverables: "serial", payment_type: "single_payment")
    @variant = Variant.create!(product: @product, title: "Global", price: 1000)
  end

  def order_item
    order = Order.create!(email: "buyer@example.com")
    order.order_items.create!(product: @product, variant: @variant, quantity: 1, price: 1000)
  end

  # --- price_euros ---

  test "price_euros= stores a euro amount in cents" do
    {
      "89.99" => 8999,
      "0.07" => 7,
      "12" => 1200,
      "12.5" => 1250,
      "1,284.50" => 128450, # comma as thousands separator
      "5,99" => 599,        # comma as decimal separator
      "€ 12" => 1200,
      " 19.99 " => 1999
    }.each do |input, cents|
      @variant.price_euros = input

      assert_equal cents, @variant.price, "price_euros = #{input.inspect}"
      assert @variant.valid?, "price_euros = #{input.inspect} should be valid"
    end
  end

  test "price_euros= with a blank value clears the price" do
    @variant.price_euros = ""

    assert_nil @variant.price
  end

  test "price_euros= keeps the old price and adds an error for input it can't read" do
    ["abc", "1.234", "12.5.0", "-5", "1e3"].each do |input|
      variant = Variant.new(product: @product, price: 1000)
      variant.price_euros = input

      assert_not variant.valid?, "price_euros = #{input.inspect} should be invalid"
      assert_includes variant.errors[:price], "must be an amount in euros, like 12.99"
      assert_equal 1000, variant.price
      assert_equal input, variant.price_euros # the form shows what was typed
    end
  end

  test "a correct price after a wrong one clears the error" do
    @variant.price_euros = "abc"
    @variant.price_euros = "15"

    assert @variant.valid?
    assert_equal 1500, @variant.price
  end

  test "price_euros shows the stored price with two decimals" do
    assert_equal "89.99", Variant.new(price: 8999).price_euros
    assert_equal "1284.50", Variant.new(price: 128450).price_euros
    assert_nil Variant.new(price: nil).price_euros
  end

  # --- stock ---

  test "stock must be a number" do
    @variant.stock = nil

    assert_not @variant.valid?
    assert @variant.errors[:stock].any?
  end

  # --- serials ---

  test "new_serial_codes= adds one serial per line, skipping blank lines and keeping repeats" do
    @variant.new_serial_codes = "AAA-1\n\n  BBB-2  \r\nAAA-1\n   \n"
    @variant.save!

    assert_equal %w[AAA-1 BBB-2 AAA-1], @variant.serials.reload.map(&:code)
    assert_nil @variant.new_serial_codes
  end

  test "available_serials leaves out sold codes and codes marked for removal" do
    @variant.serials.create!(code: "KEEP")
    @variant.serials.create!(code: "SOLD", available: false)
    @variant.serials.create!(code: "GONE")
    @variant.serials.reload.detect { |serial| serial.code == "GONE" }.mark_for_destruction

    assert_equal ["KEEP"], @variant.available_serials.map(&:code)
    assert_equal 1, @variant.live_serials_count
  end

  test "claim_serial! hands out the oldest available code and keeps stock in sync" do
    first = @variant.serials.create!(code: "FIRST")
    second = @variant.serials.create!(code: "SECOND")
    item = order_item

    claimed = @variant.claim_serial!(item)

    assert_equal first, claimed
    assert_not claimed.reload.available
    assert_equal item, claimed.order_item
    assert_equal 1, @variant.reload.stock
    assert second.reload.available
  end

  test "claim_serial! skips codes that were already sold" do
    @variant.serials.create!(code: "SOLD", available: false)
    fresh = @variant.serials.create!(code: "FRESH")

    assert_equal fresh, @variant.claim_serial!(order_item)
    assert_equal 0, @variant.reload.stock
  end

  test "claim_serial! returns nil when no code is left" do
    @variant.serials.create!(code: "SOLD", available: false)

    assert_nil @variant.claim_serial!(order_item)
  end

  test "two claims never get the same code" do
    @variant.serials.create!(code: "ONE")
    @variant.serials.create!(code: "TWO")

    codes = [@variant.claim_serial!(order_item), @variant.claim_serial!(order_item)].map(&:code)

    assert_equal %w[ONE TWO], codes
    assert_nil @variant.claim_serial!(order_item)
  end

  # --- associations ---

  test "deleting a variant keeps its order items and removes its serials" do
    item = order_item
    @variant.serials.create!(code: "LEFT")

    @variant.destroy

    assert_nil item.reload.variant_id
    assert_equal 0, Serial.where(variant_id: @variant.id).count
  end
  test "nested serials with a blank code are ignored" do
    @product.reload.update!(variants_attributes: [{ id: @variant.id, serials_attributes: [{ code: "" }, { code: "REAL-1" }] }])

    assert_equal %w[REAL-1], @variant.reload.serials.pluck(:code)
    assert_equal 1, @variant.stock
  end

  test "sale_price takes the product's sale off the price, rounded to whole cents" do
    product = Product.new(sale_percentage: 30)

    assert_equal 700, Variant.new(product: product, price: 1000).sale_price
    assert_equal 699, Variant.new(product: product, price: 999).sale_price
    assert_equal 999, Variant.new(product: Product.new, price: 999).sale_price

    product.sale_ends_on = Date.yesterday
    assert_equal 1000, Variant.new(product: product, price: 1000).sale_price
  end
end
