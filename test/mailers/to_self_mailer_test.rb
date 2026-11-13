require "test_helper"

class ToSelfMailerTest < ActionMailer::TestCase
  test "unmatched_payment tells the owner which Stripe session to refund or fulfill" do
    mail = ToSelfMailer.unmatched_payment("cs_lost", "lost@example.com", 3999, "eur")

    assert_equal [ ToSelfMailer::OWNER_EMAIL ], mail.to
    assert_includes mail.subject, "cs_lost"
    assert_includes mail.body.encoded, "lost@example.com"
    assert_includes mail.body.encoded, "39.99 EUR"
  end

  test "unmatched_payment copes with a session missing optional details" do
    mail = ToSelfMailer.unmatched_payment("cs_bare")

    assert_includes mail.body.encoded, "unknown (see Stripe)"
  end

  test "payment_mismatch shows what the order expected and what Stripe charged" do
    product = Product.create!(title: "P", visibility: "live", game_name: "dokkan", deliverables: "static", payment_type: "stripe")
    variant = Variant.create!(product: product, title: "Basic", price: 3999, stock: 1)
    order = Order.create!(email: "buyer@example.com", stripe_session_id: "cs_mismatch")
    order.order_items.create!(product: product, variant: variant, quantity: 1, price: 3999)

    mail = ToSelfMailer.payment_mismatch(order, 100, "usd")

    assert_equal [ ToSelfMailer::OWNER_EMAIL ], mail.to
    assert_includes mail.subject, order.public_id
    assert_includes mail.body.encoded, "39.99 EUR"
    assert_includes mail.body.encoded, "1.00 USD"
    assert_includes mail.body.encoded, "cs_mismatch"
  end

  # An order for one item: [order, product, variant].
  def order_for(price:, deliverables: "static", contact_information: nil)
    product = Product.create!(title: "Starter Account", visibility: "live", game_name: "dokkan",
                              deliverables: deliverables, payment_type: "stripe")
    variant = Variant.create!(product: product, title: "Android", price: price, stock: 1)
    order = Order.create!(email: "buyer@example.com", status: "paid", contact_information: contact_information)
    order.order_items.create!(product: product, variant: variant, quantity: 1, price: price)
    order
  end

  test "mail_self tells the owner what was sold, to whom and for how much" do
    order = order_for(price: 3999, contact_information: "@buyer_ig")

    mail = ToSelfMailer.mail_self(order)
    text = mail.text_part.decoded

    assert_equal [ ToSelfMailer::OWNER_EMAIL ], mail.to
    assert_equal "Order received, 39.99 EUR", mail.subject
    assert_includes text, order.public_id
    assert_includes text, "buyer@example.com"
    assert_includes text, "@buyer_ig"
    assert_includes text, "Starter Account"
    assert_includes text, "Android"
    assert_includes text, "TOTAL: €39.99"
    assert_includes mail.html_part.body.to_s, order.public_id
  end

  test "mail_self leaves out the contact line when the customer gave none" do
    mail = ToSelfMailer.mail_self(order_for(price: 1000))

    assert_not_includes mail.text_part.decoded, "Instagram / Discord"
  end

  test "mail_self uses the price that was paid, not the variant's list price" do
    order = order_for(price: 3999)
    order.order_items.first.update!(price: 3199) # bought with a 20% code

    assert_equal "Order received, 31.99 EUR", ToSelfMailer.mail_self(order).subject
  end

  test "missing_serial tells the owner which order still needs a code" do
    order = order_for(price: 1000, deliverables: "serial")

    mail = ToSelfMailer.missing_serial(order)

    assert_equal [ ToSelfMailer::OWNER_EMAIL ], mail.to
    assert_equal "ACTION NEEDED: no serial left for order #{order.public_id}", mail.subject
    assert_includes mail.body.encoded, order.public_id
    assert_includes mail.body.encoded, "buyer@example.com"
    assert_includes mail.body.encoded, "Starter Account"
    assert_includes mail.body.encoded, "Android"
  end

  test "missing_serial copes with an order whose product was deleted" do
    order = order_for(price: 1000, deliverables: "serial")
    order.order_items.first.product.destroy

    mail = ToSelfMailer.missing_serial(order.reload)

    assert_includes mail.body.encoded, order.public_id
  end
end
