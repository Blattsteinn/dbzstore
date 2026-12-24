require "test_helper"
require "minitest/mock"

class OrdersServiceTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  NOT_OPEN = ->(_id) { raise Stripe::InvalidRequestError.new("Only open sessions can be expired", nil) }
  STRIPE_DOWN = ->(_id) { raise Stripe::APIConnectionError, "down" }

  test "cancel without a session id destroys the order and never calls Stripe" do
    order = Order.create!(email: "buyer@example.com")

    Stripe::Checkout::Session.stub :expire, ->(_id) { flunk "Stripe must not be called" } do
      assert_equal :closed, OrdersService.cancel(order)
    end
    assert_not Order.exists?(order.id)
  end

  test "cancel expires an open session and destroys the order" do
    order = Order.create!(email: "buyer@example.com", stripe_session_id: "cs_open")
    expired = nil

    Stripe::Checkout::Session.stub :expire, ->(id) { expired = id } do
      assert_equal :closed, OrdersService.cancel(order)
    end
    assert_equal "cs_open", expired
    assert_not Order.exists?(order.id)
  end

  test "cancel reports paid and keeps the order when the session is already complete" do
    order = Order.create!(email: "buyer@example.com", stripe_session_id: "cs_done")

    Stripe::Checkout::Session.stub :expire, NOT_OPEN do
      Stripe::Checkout::Session.stub :retrieve, ->(_id) { Struct.new(:status).new("complete") } do
        assert_equal :paid, OrdersService.cancel(order)
      end
    end
    assert Order.exists?(order.id)
  end

  test "cancel destroys the order when the session already expired" do
    order = Order.create!(email: "buyer@example.com", stripe_session_id: "cs_expired")

    Stripe::Checkout::Session.stub :expire, NOT_OPEN do
      Stripe::Checkout::Session.stub :retrieve, ->(_id) { Struct.new(:status).new("expired") } do
        assert_equal :closed, OrdersService.cancel(order)
      end
    end
    assert_not Order.exists?(order.id)
  end

  test "cancel is unknown and keeps the order when Stripe can't be reached" do
    order = Order.create!(email: "buyer@example.com", stripe_session_id: "cs_open")

    Stripe::Checkout::Session.stub :expire, STRIPE_DOWN do
      assert_equal :unknown, OrdersService.cancel(order)
    end

    Stripe::Checkout::Session.stub :expire, NOT_OPEN do
      Stripe::Checkout::Session.stub :retrieve, STRIPE_DOWN do
        assert_equal :unknown, OrdersService.cancel(order)
      end
    end
    assert Order.exists?(order.id)
  end

  def sellable_variant
    product = Product.create!(title: "Acc", game_name: "dokkan", visibility: "live",
                              deliverables: "static", payment_type: "single_payment")
    Variant.create!(product: product, title: "Basic", price: 1000, stock: 2)
  end

  def order_for(variant)
    order = Order.create!(email: "buyer@example.com")
    order.order_items.create!(product: variant.product, variant: variant, quantity: 1, price: 1000)
    order
  end

  def enqueued_mails
    enqueued_jobs.select { |job| job[:job] == ActionMailer::MailDeliveryJob }.map { |job| job[:args].first(2) }
  end

  test "fulfill takes stock, marks the order paid, makes a thank-you code for that game and queues the emails" do
    variant = sellable_variant
    order = order_for(variant)

    assert_difference "Discount.count", 1 do
      assert_equal true, OrdersService.fulfill(order)
    end

    assert order.reload.paid?
    assert_equal 1, variant.reload.stock
    discount = Discount.last
    assert_equal ["dokkan", 20, 1, 1], [discount.game_name, discount.percentage, discount.amount, discount.remaining]
    assert_in_delta 3.months.from_now, discount.expires_at, 60
    assert_equal [["PurchaseSuccessMailerStatic", "successful_purchase"], ["ToSelfMailer", "mail_self"]], enqueued_mails
  end

  test "fulfill a second time changes nothing and returns false" do
    variant = sellable_variant
    order = order_for(variant)
    OrdersService.fulfill(order)

    assert_no_difference "Discount.count" do
      assert_equal false, OrdersService.fulfill(order)
    end
    assert_equal 1, variant.reload.stock
  end

  test "fulfill a second time queues no emails" do
    order = order_for(sellable_variant)
    OrdersService.fulfill(order)

    assert_no_enqueued_jobs { OrdersService.fulfill(order) }
  end

  test "fulfill an order without items still marks it paid, with a code for any game" do
    order = Order.create!(email: "buyer@example.com")

    assert_equal true, OrdersService.fulfill(order)

    assert order.reload.paid?
    assert_nil Discount.last.game_name
    assert_includes enqueued_mails, ["PurchaseSuccessMailerStatic", "successful_purchase"]
  end
end
