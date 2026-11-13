require "test_helper"

class OrderItemTest < ActiveSupport::TestCase
  setup do
    @product = Product.create!(title: "Key", game_name: "dokkan", visibility: "live",
                               deliverables: "serial", payment_type: "single_payment")
    @variant = Variant.create!(product: @product, title: "Global", price: 1000)
    @order = Order.create!(email: "buyer@example.com")
    @item = @order.order_items.create!(product: @product, variant: @variant, quantity: 1, price: 800)
  end

  test "an item needs an order, a product and a variant" do
    item = OrderItem.new(quantity: 1, price: 800)

    assert_not item.valid?
    assert item.errors[:order].any?
    assert item.errors[:product].any?
    assert item.errors[:variant].any?
  end

  test "the price is a snapshot: changing the variant's price later doesn't change it" do
    @variant.update!(price: 5000)

    assert_equal 800, @item.reload.price
  end

  test "deleting the product keeps the item and its price" do
    # Reloaded: @product still holds the empty variants list from before @variant existed.
    @product.reload.destroy

    @item.reload
    assert_nil @item.product_id
    assert_nil @item.variant_id
    assert_equal 800, @item.price
  end

  test "deleting the order deletes its items" do
    @order.destroy

    assert_not OrderItem.exists?(@item.id)
  end

  test "deleting an item keeps the serial it was delivered with" do
    serial = @variant.serials.create!(code: "ABCD-1234", available: false, order_item: @item)

    assert_equal serial, @item.serial
    @item.destroy

    assert_nil serial.reload.order_item_id
    assert_not serial.available
  end
end
