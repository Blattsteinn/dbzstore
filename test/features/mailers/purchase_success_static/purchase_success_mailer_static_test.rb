require "test_helper"

class PurchaseSuccessMailerStaticTest < ActionMailer::TestCase
  setup do
    product = Product.create!(title: "Starter Account", game_name: "dokkan", visibility: "live",
                              deliverables: "static", payment_type: "single_payment")
    variant = Variant.create!(product: product, title: "Android", price: 3999, stock: 1)
    @order = Order.create!(email: "buyer@example.com", status: "paid")
    @order.order_items.create!(product: product, variant: variant, quantity: 1, price: 3999)
    @discount = Discount.create!(code: "THANKS20", amount: 1, remaining: 1, percentage: 20, game_name: "dokkan")
  end

  test "it goes to the customer with the order id in the subject" do
    mail = PurchaseSuccessMailerStatic.successful_purchase(@order, @discount)

    assert_equal ["buyer@example.com"], mail.to
    assert_equal ["noreply@accountrift.com"], mail.from
    assert_equal "Order #{@order.public_id} delivery", mail.subject
  end

  test "it lists what was bought and how to get the account linked" do
    text = PurchaseSuccessMailerStatic.successful_purchase(@order, @discount).text_part.decoded

    assert_includes text, "##{@order.public_id}"
    assert_includes text, "Starter Account"
    assert_includes text, "Android"
    assert_includes text, "Total: €39.99"
    assert_includes text, "ACCOUNT DELIVERY INSTRUCTIONS"
  end

  test "it carries the thank-you code, the game it is locked to and its expiry" do
    mail = PurchaseSuccessMailerStatic.successful_purchase(@order, @discount)
    text = mail.text_part.decoded

    assert_includes text, "Discount code: THANKS20"
    assert_includes text, "20% off"
    assert_includes text, "Valid only on Dokkan accounts"
    assert_includes text, "Expires #{@discount.expires_at.strftime('%b %d, %Y')}"
    assert_includes mail.html_part.body.to_s, "THANKS20"
  end

  test "a code for any game doesn't mention a game" do
    @discount.update!(game_name: nil)

    text = PurchaseSuccessMailerStatic.successful_purchase(@order, @discount).text_part.decoded

    assert_includes text, "Discount code: THANKS20"
    assert_not_includes text, "Valid only on"
  end

  test "it says the thank-you code does not work on products on sale" do
    mail = PurchaseSuccessMailerStatic.successful_purchase(@order, @discount)

    [mail.text_part, mail.html_part].each do |part|
      assert_includes part.decoded, "It can't be used on products that are already on sale."
    end
  end
end
