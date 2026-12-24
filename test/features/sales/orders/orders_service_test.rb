require "test_helper"
require "minitest/mock"

class OrdersServiceTest < ActiveSupport::TestCase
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
end
