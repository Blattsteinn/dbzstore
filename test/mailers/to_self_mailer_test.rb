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
end
