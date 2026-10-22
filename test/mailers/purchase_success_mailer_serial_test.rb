require "test_helper"

class PurchaseSuccessMailerSerialTest < ActionMailer::TestCase
  setup do
    product = Product.create!(title: "Key", game_name: "dokkan", visibility: "live",
                              deliverables: "serial", payment_type: "single_payment")
    variant = Variant.create!(product: product, title: "Global", price: 1000)
    @order = Order.create!(email: "buyer@example.com", status: "paid")
    item = @order.order_items.create!(product: product, variant: variant, quantity: 1, price: 1000)
    @serial = variant.serials.create!(code: "ABCD-1234", available: false, order_item: item)
    @discount = Discount.create!(code: "THANKS20", amount: 1, remaining: 1, percentage: 20, game_name: "dokkan")
  end

  test "emails the serial code to the customer" do
    mail = PurchaseSuccessMailerSerial.successful_purchase(@order, @discount, @serial)

    assert_equal ["buyer@example.com"], mail.to
    assert_equal "Order #{@order.public_id} delivery", mail.subject
    assert_includes mail.html_part.body.to_s, "ABCD-1234"
    assert_includes mail.text_part.body.to_s, "ABCD-1234"
    assert_includes mail.text_part.body.to_s, "THANKS20"
  end

  test "without a serial it says the code follows manually" do
    mail = PurchaseSuccessMailerSerial.successful_purchase(@order, @discount, nil)

    assert_includes mail.text_part.body.to_s, "sent to you manually shortly"
    assert_not_includes mail.text_part.body.to_s, "ABCD-1234"
  end
end
