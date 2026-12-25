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
    assert_enqueued_with(job: StripeFeeJob, args: [order])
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

  def place(variant, code: nil)
    OrdersService.place(variant: variant, email: "buyer@example.com", contact_information: "DiscordName", code: code)
  end

  def start_payment(order)
    OrdersService.start_payment(order, success_url: "https://shop.test/done", cancel_url: "https://shop.test/cancel")
  end

  test "place creates a pending order with the discounted price and takes one discount use" do
    variant = sellable_variant
    discount = Discount.create!(code: "SAVE15", amount: 5, remaining: 5, percentage: 15)

    order = place(variant, code: "SAVE15")

    assert_equal ["pending", "buyer@example.com", "DiscordName", 15],
                 [order.status, order.email, order.contact_information, order.discount_percentage]
    item = order.order_items.sole
    assert_equal [variant, variant.product, 1, 850], [item.variant, item.product, item.quantity, item.price]
    assert_equal 4, discount.reload.remaining
  end

  test "place gives the discount use back and leaves no order when the item can't be saved" do
    variant = sellable_variant
    discount = Discount.create!(code: "SAVE15", amount: 5, remaining: 5, percentage: 15)

    OrderItem.stub :create!, ->(*) { raise ActiveRecord::RecordInvalid.new(OrderItem.new) } do
      assert_no_difference "Order.count" do
        assert_raises(ActiveRecord::RecordInvalid) { place(variant, code: "SAVE15") }
      end
    end
    assert_equal 5, discount.reload.remaining
  end

  test "start_payment opens a Stripe session for the order, stores its id and returns its url" do
    order = place(sellable_variant)
    captured = nil
    session = Struct.new(:id, :url).new("cs_new", "https://checkout.stripe.com/pay/cs_new")

    Stripe::Checkout::Session.stub :create, ->(params) { captured = params; session } do
      assert_equal "https://checkout.stripe.com/pay/cs_new", start_payment(order)
    end

    assert_equal "cs_new", order.reload.stripe_session_id
    assert_equal ["buyer@example.com", order.id.to_s, "https://shop.test/done", "https://shop.test/cancel"],
                 captured.values_at(:customer_email, :client_reference_id, :success_url, :cancel_url)
    assert_equal [{ quantity: 1, price_data: { currency: "eur", unit_amount: 1000, product_data: { name: "Acc (Basic)" } } }],
                 captured[:line_items]
  end

  test "start_payment removes the order, gives the discount use back and raises when Stripe fails" do
    discount = Discount.create!(code: "SAVE15", amount: 5, remaining: 5, percentage: 15)
    order = place(sellable_variant, code: "SAVE15")

    Stripe::Checkout::Session.stub :create, STRIPE_DOWN do
      assert_raises(Stripe::APIConnectionError) { start_payment(order) }
    end

    assert_not Order.exists?(order.id)
    assert_equal 5, discount.reload.remaining
  end

  test "place charges the sale price without a code" do
    variant = sellable_variant
    variant.product.update!(sale_percentage: 30)

    order = OrdersService.place(variant: variant, email: "buyer@example.com", contact_information: nil, code: nil)

    assert_equal 700, order.order_items.first.price
    assert_equal 0, order.discount_percentage
    assert_nil order.discount
    assert_equal 1000, variant.reload.price
  end

  test "place ignores a discount code on a product on sale and does not use it up" do
    variant = sellable_variant
    variant.product.update!(sale_percentage: 30)
    discount = Discount.create!(code: "SAVE20", amount: 5, remaining: 5, percentage: 20)

    order = OrdersService.place(variant: variant, email: "buyer@example.com", contact_information: nil, code: "SAVE20")

    assert_equal 700, order.order_items.first.price
    assert_equal 0, order.discount_percentage
    assert_nil order.discount
    assert_equal 5, discount.reload.remaining
  end

  test "ending a sale does not change the price of an order already placed" do
    variant = sellable_variant
    variant.product.update!(sale_percentage: 30)
    order = OrdersService.place(variant: variant, email: "buyer@example.com", contact_information: nil, code: nil)

    variant.product.update!(sale_percentage: 0)

    assert_equal 700, order.reload.total
  end
end
