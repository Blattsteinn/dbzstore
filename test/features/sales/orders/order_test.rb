require "test_helper"
require "minitest/mock"

class OrderTest < ActiveSupport::TestCase
  test "destroy_if_pending destroys a pending order and frees its discount use" do
    discount = Discount.create!(code: "HOLD", amount: 1, remaining: 0)
    order = Order.create!(email: "a@example.com", discount: discount)

    assert order.destroy_if_pending
    assert_not Order.exists?(order.id)
    assert_equal 1, discount.reload.remaining
  end

  test "destroy_if_pending leaves a paid order alone" do
    order = Order.create!(email: "a@example.com", status: "paid")

    assert_not order.destroy_if_pending
    assert Order.exists?(order.id)
  end

  test "destroy_if_pending on an order someone else already destroyed is a no-op" do
    discount = Discount.create!(code: "TWICE", amount: 2, remaining: 0)
    order = Order.create!(email: "a@example.com", discount: discount)
    Order.find(order.id).destroy # e.g. the expiry webhook got there first

    assert_not order.destroy_if_pending
    assert_equal 1, discount.reload.remaining # given back once, not twice
  end

  test "email and contact information have a maximum length" do
    order = Order.new(email: "#{'a' * 250}@example.com", contact_information: "x" * 101)

    assert_not order.valid?
    assert order.errors[:email].any?
    assert order.errors[:contact_information].any?

    assert Order.new(email: "buyer@example.com", contact_information: "x" * 100).valid?
  end

  test "a new order is pending and gets a 20-character public id" do
    order = Order.create!(email: "buyer@example.com")

    assert_equal "pending", order.status
    assert_not order.paid?
    assert_match(/\A[A-Z0-9]{20}\z/, order.public_id)
    assert_not_equal order.public_id, Order.create!(email: "buyer@example.com").public_id
  end

  test "the public id never changes once set" do
    order = Order.create!(email: "buyer@example.com")

    assert_no_changes -> { order.reload.public_id } do
      order.update!(status: "paid")
    end
    assert order.paid?
  end

  test "the status is pending, paid or refunded and nothing else" do
    Order::STATUSES.each do |status|
      assert Order.new(email: "buyer@example.com", status: status).valid?, "#{status} should be valid"
    end

    assert_not Order.new(email: "buyer@example.com", status: "shipped").valid?
    assert_not Order.new(email: "", status: "pending").valid?
  end

  test "an older order with an over-long email can still change status" do
    order = Order.create!(email: "buyer@example.com")
    order.update_columns(email: "#{'a' * 300}@example.com")

    assert order.update(status: "refunded")
  end

  test "deleting a paid order does not give its discount use back" do
    discount = Discount.create!(code: "SPENT", amount: 1, remaining: 0)
    order = Order.create!(email: "buyer@example.com", status: "paid", discount: discount)

    order.destroy

    assert_equal 0, discount.reload.remaining
  end

  # --- close_stripe_session ---

  NOT_OPEN = ->(_id) { raise Stripe::InvalidRequestError.new("Only open sessions can be expired", nil) }
  STRIPE_DOWN = ->(_id) { raise Stripe::APIConnectionError, "down" }

  test "close_stripe_session without a session id is closed and never calls Stripe" do
    order = Order.create!(email: "buyer@example.com")

    Stripe::Checkout::Session.stub :expire, ->(_id) { flunk "Stripe must not be called" } do
      assert_equal :closed, order.close_stripe_session
    end
  end

  test "close_stripe_session expires an open session" do
    order = Order.create!(email: "buyer@example.com", stripe_session_id: "cs_open")
    expired = nil

    Stripe::Checkout::Session.stub :expire, ->(id) { expired = id } do
      assert_equal :closed, order.close_stripe_session
    end
    assert_equal "cs_open", expired
  end

  test "close_stripe_session reports paid when the session is already complete" do
    order = Order.create!(email: "buyer@example.com", stripe_session_id: "cs_done")

    Stripe::Checkout::Session.stub :expire, NOT_OPEN do
      Stripe::Checkout::Session.stub :retrieve, ->(_id) { Struct.new(:status).new("complete") } do
        assert_equal :paid, order.close_stripe_session
      end
    end
  end

  test "close_stripe_session reports closed when the session already expired" do
    order = Order.create!(email: "buyer@example.com", stripe_session_id: "cs_expired")

    Stripe::Checkout::Session.stub :expire, NOT_OPEN do
      Stripe::Checkout::Session.stub :retrieve, ->(_id) { Struct.new(:status).new("expired") } do
        assert_equal :closed, order.close_stripe_session
      end
    end
  end

  test "close_stripe_session is unknown when Stripe can't be reached" do
    order = Order.create!(email: "buyer@example.com", stripe_session_id: "cs_open")

    Stripe::Checkout::Session.stub :expire, STRIPE_DOWN do
      assert_equal :unknown, order.close_stripe_session
    end

    Stripe::Checkout::Session.stub :expire, NOT_OPEN do
      Stripe::Checkout::Session.stub :retrieve, STRIPE_DOWN do
        assert_equal :unknown, order.close_stripe_session
      end
    end
  end

  # --- fulfill! ---

  test "fulfill! takes stock, marks the order paid and makes a thank-you code for that game" do
    product = Product.create!(title: "Acc", game_name: "dokkan", visibility: "live",
                              deliverables: "static", payment_type: "single_payment")
    variant = Variant.create!(product: product, title: "Basic", price: 1000, stock: 2)
    order = Order.create!(email: "buyer@example.com")
    order.order_items.create!(product: product, variant: variant, quantity: 1, price: 1000)

    discount, serial, deliverables = order.fulfill!

    assert order.reload.paid?
    assert_equal 1, variant.reload.stock
    assert_nil serial
    assert_equal "static", deliverables
    assert_equal ["dokkan", 20, 1, 1], [discount.game_name, discount.percentage, discount.amount, discount.remaining]
    assert_in_delta 3.months.from_now, discount.expires_at, 60
  end

  test "fulfill! a second time changes nothing and returns no discount" do
    product = Product.create!(title: "Acc", game_name: "dokkan", visibility: "live",
                              deliverables: "static", payment_type: "single_payment")
    variant = Variant.create!(product: product, title: "Basic", price: 1000, stock: 2)
    order = Order.create!(email: "buyer@example.com")
    order.order_items.create!(product: product, variant: variant, quantity: 1, price: 1000)
    order.fulfill!

    assert_no_difference "Discount.count" do
      assert_nil order.fulfill!.first
    end
    assert_equal 1, variant.reload.stock
  end
  test "fulfill! an order without items still marks it paid, with a code for any game" do
    order = Order.create!(email: "buyer@example.com")

    discount, serial, deliverables = order.fulfill!

    assert order.reload.paid?
    assert_nil discount.game_name
    assert_nil serial
    assert_equal "static", deliverables
  end
end
