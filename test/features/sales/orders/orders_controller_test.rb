require "test_helper"
require "test_helper"
require "minitest/mock"

class OrdersControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @product = Product.create!(
      title: "Test Product",
      deliverables: "static",
      payment_type: "single_payment",
      visibility: "live",
      game_name: "dokkan"
    )
    @variant = Variant.create!(product: @product, title: "Basic", price: 1000, stock: 5)
    @email = "buyer@example.com"
  end

  # ---------------------------------------------------------------
  # POST /orders (create)
  # ---------------------------------------------------------------
  test "contact_information param is registered" do
    fake_session = Struct.new(:id, :url).new("cs_test_123", "https://checkout.stripe.com/pay/cs_test_123")

    Stripe::Checkout::Session.stub :create, ->(params) { fake_session } do
      assert_difference ["Order.count", "OrderItem.count"], 1 do
        post orders_url, params: {
          email: @email,
          variant_id: @variant.id,
          quantity: 1,
          contact_information: "DiscordName"
        }
      end
    end

    order = Order.last
    assert_equal @email, order.email
    assert_equal "DiscordName", order.contact_information
  end

  test "honeypot field blocks the request without creating an order" do
    assert_no_difference ["Order.count", "OrderItem.count"] do
      post orders_url, params: {
        contact_me_by_fax_only: "spam",
        email: @email,
        variant_id: @variant.id,
        quantity: 1
      }
    end

    assert_response :ok
  end

  test "invalid email redirects home with an alert" do
    assert_no_difference "Order.count" do
      post orders_url, params: { email: "not-an-email", variant_id: @variant.id, quantity: 1 }
    end

    assert_redirected_to root_path
    assert_equal "Wrong inputs", flash[:alert]
  end

  test "an over-long email is rejected without creating an order" do
    assert_no_difference "Order.count" do
      post orders_url, params: { email: "#{'a' * 250}@example.com", variant_id: @variant.id, quantity: 1 }
    end

    assert_redirected_to root_path
    assert_equal "Wrong inputs", flash[:alert]
  end

  test "over-long contact information is rejected without creating an order" do
    assert_no_difference "Order.count" do
      post orders_url, params: {
        email: @email, variant_id: @variant.id, quantity: 1,
        contact_information: "x" * (Order::CONTACT_MAX_LENGTH + 1)
      }
    end

    assert_redirected_to root_path
    assert_equal "Wrong inputs", flash[:alert]
  end

  test "missing variant_id redirects home with an alert" do
    assert_no_difference "Order.count" do
      post orders_url, params: { email: @email, quantity: 1 }
    end

    assert_redirected_to root_path
    assert_equal "Wrong inputs", flash[:alert]
  end

  test "missing quantity redirects home with an alert" do
    assert_no_difference "Order.count" do
      post orders_url, params: { email: @email, variant_id: @variant.id }
    end

    assert_redirected_to root_path
    assert_equal "Wrong inputs", flash[:alert]
  end

  test "any quantity of not 1 redirects to products with an invalid quantity alert" do
    assert_no_difference "Order.count" do
      post orders_url, params: { email: @email, variant_id: @variant.id, quantity: 2 }
    end

    assert_redirected_to root_path
    assert_equal "Invalid quantity", flash[:alert]
  end

  test "quantity below 1 redirects to products with an invalid quantity alert" do
    assert_no_difference "Order.count" do
      post orders_url, params: { email: @email, variant_id: @variant.id, quantity: 0 }
    end

    assert_redirected_to root_path
    assert_equal "Invalid quantity", flash[:alert]
  end

  test "unknown variant_id redirects to products with an invalid product alert" do
    assert_no_difference "Order.count" do
      post orders_url, params: { email: @email, variant_id: 999_999, quantity: 1 }
    end

    assert_redirected_to root_path
    assert_equal "Invalid product", flash[:alert]
  end

  # Every rejected checkout: no order, no Stripe call, discount use untouched.
  def assert_checkout_rejected
    discount = Discount.create!(code: "SAVE20", amount: 10, remaining: 5, percentage: 20)

    Stripe::Checkout::Session.stub :create, ->(_params) { flunk "Stripe must not be called" } do
      assert_no_difference "Order.count" do
        post orders_url, params: { email: @email, variant_id: @variant.id, quantity: 1, code: "SAVE20" }
      end
    end

    assert_equal 5, discount.reload.remaining
  end

  test "a hidden product can't be bought by posting its variant id" do
    @product.update!(visibility: "hidden")

    assert_checkout_rejected
    assert_redirected_to root_path
    assert_equal "Invalid product", flash[:alert]
  end

  test "a sold-out variant can't be bought" do
    @variant.update!(stock: 0)

    assert_checkout_rejected
    assert_redirected_to game_product_path(@product.game_name, @product)
    assert_equal "Sorry, this option is sold out.", flash[:alert]
  end

  test "a variant without a price can't be bought" do
    @variant.update!(price: 0)

    assert_checkout_rejected
    assert_redirected_to root_path
  end

  test "valid params create an order and order item, then redirect to stripe" do
    fake_session = Struct.new(:id, :url).new("cs_test_123", "https://checkout.stripe.com/pay/cs_test_123")
    captured = nil

    Stripe::Checkout::Session.stub :create, ->(params) { captured = params; fake_session } do
      assert_difference ["Order.count", "OrderItem.count"], 1 do
        post orders_url, params: { email: @email, variant_id: @variant.id, quantity: 1 }
      end
    end

    order = Order.last
    assert_equal @email, order.email
    assert_equal "pending", order.status
    assert_equal "cs_test_123", order.stripe_session_id
    assert order.public_id.present?

    item = order.order_items.first
    assert_equal @variant.id, item.variant_id
    assert_equal @product.id, item.product_id
    assert_equal 1, item.quantity
    assert_equal @variant.price, item.price

    # The Stripe session was configured with the right payload.
    assert_equal "payment", captured[:mode]
    assert_equal @email, captured[:customer_email]
    assert_equal order.id.to_s, captured[:client_reference_id]
    assert_equal @variant.price, captured[:line_items].first[:price_data][:unit_amount]

    assert_redirected_to "https://checkout.stripe.com/pay/cs_test_123"
  end

  # ---------------------------------------------------------------
  # POST /orders (create) — purchase with a discount code
  # ---------------------------------------------------------------

  test "valid params with a discount code apply the discount to the order and the price" do
    discount = Discount.create!(code: "SAVE20", amount: 10, remaining: 5, percentage: 20)
    fake_session = Struct.new(:id, :url).new("cs_test_123", "https://checkout.stripe.com/pay/cs_test_123")
    captured = nil

    Stripe::Checkout::Session.stub :create, ->(params) { captured = params; fake_session } do
      assert_difference ["Order.count", "OrderItem.count"], 1 do
        post orders_url, params: {
          email: @email,
          variant_id: @variant.id,
          quantity: 1,
          code: "SAVE20"
        }
      end
    end

    order = Order.last
    assert_equal discount.id, order.discount_id
    assert_equal 20, order.discount_percentage
    # The use is taken when the checkout starts, not when it's paid.
    assert_equal 4, discount.reload.remaining

    # 20% off a 1000 price variant -> 800, reflected both on the order item
    # and in the Stripe session line item.
    assert_equal 800, order.order_items.first.price
    assert_equal 800, captured[:line_items].first[:price_data][:unit_amount]
  end

  test "a single-use code only discounts the first of two simultaneous checkouts" do
    discount = Discount.create!(code: "ONCE20", amount: 1, remaining: 1, percentage: 20)
    # Each checkout gets its own Stripe session (orders.stripe_session_id is unique).
    sessions = %w[cs_test_1 cs_test_2].map { |id| Struct.new(:id, :url).new(id, "https://checkout.stripe.com/pay/#{id}") }

    Stripe::Checkout::Session.stub :create, ->(params) { sessions.shift } do
      2.times do
        post orders_url, params: { email: @email, variant_id: @variant.id, quantity: 1, code: "ONCE20" }
      end
    end

    first, second = Order.order(:id).last(2)
    assert_equal discount.id, first.discount_id
    assert_equal 800, first.order_items.first.price
    assert_nil second.discount_id
    assert_equal 1000, second.order_items.first.price
    assert_equal 0, discount.reload.remaining
  end

  test "a Stripe error gives the discount use back" do
    discount = Discount.create!(code: "SAVE20", amount: 10, remaining: 5, percentage: 20)

    Stripe::Checkout::Session.stub :create, ->(params) { raise Stripe::APIConnectionError, "down" } do
      assert_no_difference "Order.count" do
        post orders_url, params: { email: @email, variant_id: @variant.id, quantity: 1, code: "SAVE20" }
      end
    end

    assert_equal 5, discount.reload.remaining
    # Stripe's own message stays in the log
    assert_equal "Payment could not be started. Please try again in a moment.", flash[:alert]
  end

  test "a checkout that can't be saved gives the discount use back and leaves no order" do
    discount = Discount.create!(code: "SAVE20", amount: 10, remaining: 5, percentage: 20)

    OrderItem.stub :create!, ->(*) { raise ActiveRecord::RecordInvalid.new(OrderItem.new) } do
      assert_no_difference "Order.count" do
        post orders_url, params: { email: @email, variant_id: @variant.id, quantity: 1, code: "SAVE20" }
      end
    end

    assert_equal 5, discount.reload.remaining
    assert_redirected_to game_products_path(@product.game_name)
    assert_equal "Payment could not be started. Please try again in a moment.", flash[:alert]
  end

  test "checkout sessions expire after 30 minutes" do
    fake_session = Struct.new(:id, :url).new("cs_test_123", "https://checkout.stripe.com/pay/cs_test_123")
    captured = nil

    Stripe::Checkout::Session.stub :create, ->(params) { captured = params; fake_session } do
      post orders_url, params: { email: @email, variant_id: @variant.id, quantity: 1 }
    end

    assert_in_delta 30.minutes.from_now.to_i, captured[:expires_at], 5
  end

  test "a missing email redirects instead of raising" do
    assert_no_difference "Order.count" do
      post orders_url, params: { variant_id: @variant.id, quantity: 1 }
    end

    assert_redirected_to root_path
  end

  test "an invalid quantity does not use up the discount code" do
    discount = Discount.create!(code: "SAVE20", amount: 10, remaining: 5, percentage: 20)

    post orders_url, params: { email: @email, variant_id: @variant.id, quantity: 2, code: "SAVE20" }

    assert_equal 5, discount.reload.remaining
  end

  test "an unknown discount code is ignored and the order keeps the full price" do
    fake_session = Struct.new(:id, :url).new("cs_test_123", "https://checkout.stripe.com/pay/cs_test_123")

    Stripe::Checkout::Session.stub :create, ->(params) { fake_session } do
      assert_difference ["Order.count", "OrderItem.count"], 1 do
        post orders_url, params: {
          email: @email,
          variant_id: @variant.id,
          quantity: 1,
          code: "DOES_NOT_EXIST"
        }
      end
    end

    order = Order.last
    assert_nil order.discount_id
    assert_equal 0, order.discount_percentage
    assert_equal @variant.price, order.order_items.first.price
  end

  test "a missing discount code is ignored and the order keeps the full price" do
    fake_session = Struct.new(:id, :url).new("cs_test_123", "https://checkout.stripe.com/pay/cs_test_123")

    Stripe::Checkout::Session.stub :create, ->(params) { fake_session } do
      assert_difference ["Order.count", "OrderItem.count"], 1 do
        post orders_url, params: {
          email: @email,
          variant_id: @variant.id,
          quantity: 1
        }
      end
    end

    order = Order.last
    assert_nil order.discount_id
    assert_equal 0, order.discount_percentage
    assert_equal @variant.price, order.order_items.first.price
  end

  test "a discount code locked to another game is ignored and the order keeps the full price" do
    Discount.create!(code: "LEGENDS20", amount: 10, remaining: 5, percentage: 20, game_name: "legends")
    fake_session = Struct.new(:id, :url).new("cs_test_123", "https://checkout.stripe.com/pay/cs_test_123")

    Stripe::Checkout::Session.stub :create, ->(params) { fake_session } do
      assert_difference ["Order.count", "OrderItem.count"], 1 do
        post orders_url, params: {
          email: @email,
          variant_id: @variant.id,
          quantity: 1,
          code: "LEGENDS20"
        }
      end
    end

    order = Order.last
    assert_nil order.discount_id
    assert_equal 0, order.discount_percentage
    assert_equal @variant.price, order.order_items.first.price
  end

  test "an expired discount code is ignored at order time and the order keeps the full price" do
    Discount.create!(code: "OLD20", amount: 10, remaining: 5, percentage: 20, expires_at: 1.day.ago)
    fake_session = Struct.new(:id, :url).new("cs_test_123", "https://checkout.stripe.com/pay/cs_test_123")

    Stripe::Checkout::Session.stub :create, ->(params) { fake_session } do
      assert_difference ["Order.count", "OrderItem.count"], 1 do
        post orders_url, params: {
          email: @email,
          variant_id: @variant.id,
          quantity: 1,
          code: "OLD20"
        }
      end
    end

    order = Order.last
    assert_nil order.discount_id
    assert_equal 0, order.discount_percentage
    assert_equal @variant.price, order.order_items.first.price
  end

  test "an exhausted discount code is ignored at order time and the order keeps the full price" do
    Discount.create!(code: "GONE", amount: 10, remaining: 0, percentage: 20)
    fake_session = Struct.new(:id, :url).new("cs_test_123", "https://checkout.stripe.com/pay/cs_test_123")

    Stripe::Checkout::Session.stub :create, ->(params) { fake_session } do
      assert_difference ["Order.count", "OrderItem.count"], 1 do
        post orders_url, params: {
          email: @email,
          variant_id: @variant.id,
          quantity: 1,
          code: "GONE"
        }
      end
    end

    order = Order.last
    assert_nil order.discount_id
    assert_equal 0, order.discount_percentage
    assert_equal @variant.price, order.order_items.first.price
  end

  # ---------------------------------------------------------------
  # GET /orders/:public_id/cancel (cancel_stripe_checkout)
  # ---------------------------------------------------------------

  test "cancel with an unknown public_id returns 404" do
    get cancel_stripe_checkout_order_url(public_id: "DOES_NOT_EXIST")
    assert_response :not_found
  end

  test "cancel destroys a pending order and redirects" do
    order = Order.create!(email: @email)
    OrderItem.create!(order: order, product: @product, variant: @variant, quantity: 1, price: @variant.price)

    assert_difference "Order.count", -1 do
      get cancel_stripe_checkout_order_url(public_id: order.public_id)
    end

    assert_redirected_to game_products_path(@product.game_name)
    assert_equal "Payment was cancelled", flash[:alert]
  end

  test "cancel of an order whose product is gone redirects home instead of raising" do
    order = Order.create!(email: @email)

    assert_difference "Order.count", -1 do
      get cancel_stripe_checkout_order_url(public_id: order.public_id)
    end

    assert_redirected_to root_path
    assert_equal "Payment was cancelled", flash[:alert]
  end

  test "cancel closes the Stripe session before destroying the order" do
    order = Order.create!(email: @email, stripe_session_id: "cs_open")
    OrderItem.create!(order: order, product: @product, variant: @variant, quantity: 1, price: @variant.price)
    expired = nil

    Stripe::Checkout::Session.stub :expire, ->(id) { expired = id } do
      assert_difference "Order.count", -1 do
        get cancel_stripe_checkout_order_url(public_id: order.public_id)
      end
    end

    assert_equal "cs_open", expired
    assert_redirected_to game_products_path(@product.game_name)
  end

  test "cancel keeps an order whose session was already paid" do
    order = Order.create!(email: @email, stripe_session_id: "cs_paid")
    OrderItem.create!(order: order, product: @product, variant: @variant, quantity: 1, price: @variant.price)
    not_open = ->(id) { raise Stripe::InvalidRequestError.new("Only open sessions can be expired", nil) }
    complete = Struct.new(:status).new("complete")

    Stripe::Checkout::Session.stub :expire, not_open do
      Stripe::Checkout::Session.stub :retrieve, ->(id) { complete } do
        assert_no_difference "Order.count" do
          get cancel_stripe_checkout_order_url(public_id: order.public_id)
        end
      end
    end

    assert_redirected_to instructions_url
  end

  test "cancel destroys an order whose session already expired" do
    order = Order.create!(email: @email, stripe_session_id: "cs_expired")
    OrderItem.create!(order: order, product: @product, variant: @variant, quantity: 1, price: @variant.price)
    not_open = ->(id) { raise Stripe::InvalidRequestError.new("Only open sessions can be expired", nil) }

    Stripe::Checkout::Session.stub :expire, not_open do
      Stripe::Checkout::Session.stub :retrieve, ->(id) { Struct.new(:status).new("expired") } do
        assert_difference "Order.count", -1 do
          get cancel_stripe_checkout_order_url(public_id: order.public_id)
        end
      end
    end
  end

  test "cancel keeps the order when Stripe can't be reached" do
    order = Order.create!(email: @email, stripe_session_id: "cs_unknown")
    OrderItem.create!(order: order, product: @product, variant: @variant, quantity: 1, price: @variant.price)

    Stripe::Checkout::Session.stub :expire, ->(id) { raise Stripe::APIConnectionError, "down" } do
      assert_no_difference "Order.count" do
        get cancel_stripe_checkout_order_url(public_id: order.public_id)
      end
    end

    assert_redirected_to game_products_path(@product.game_name)
    assert_equal "Payment was cancelled", flash[:alert]
  end

  test "cancel gives the order's discount use back" do
    discount = Discount.create!(code: "ONCE20", amount: 1, remaining: 0, percentage: 20)
    order = Order.create!(email: @email, discount: discount, discount_percentage: 20)
    OrderItem.create!(order: order, product: @product, variant: @variant, quantity: 1, price: 800)

    get cancel_stripe_checkout_order_url(public_id: order.public_id)

    assert_equal 1, discount.reload.remaining
  end

  test "cancel does not destroy a non-pending order" do
    order = Order.create!(email: @email, status: "paid")

    assert_no_difference "Order.count" do
      get cancel_stripe_checkout_order_url(public_id: order.public_id)
    end

    # NOTE: this currently raises ActionView::MissingTemplate (500) because the
    # action returns without redirecting/rendering for non-pending orders.
    # Add an else branch that redirects (e.g. to the order/game page).
    assert_redirected_to instructions_path
  end

  # ---------------------------------------------------------------
  # PATCH /orders/:id (update) — admin only
  # ---------------------------------------------------------------

  test "update redirects unauthenticated visitors to sign in" do
    order = Order.create!(email: @email)

    patch order_url(order), params: { order: { status: "paid" } }

    assert_redirected_to new_user_session_path
    assert_equal "pending", order.reload.status
  end

  test "update blocks non-admin users" do
    sign_in User.create!(email: "user@example.com", password: "password123")
    order = Order.create!(email: @email)

    patch order_url(order), params: { order: { status: "paid" } }

    assert_redirected_to root_path
    assert_equal "You must be an admin", flash[:alert]
    assert_equal "pending", order.reload.status
  end

  test "admin can update the order status" do
    sign_in User.create!(email: "admin@example.com", password: "password123", admin: true)
    order = Order.create!(email: @email)

    patch order_url(order), params: { order: { status: "paid" } }

    assert_redirected_to dashboard_order_path(order)
    assert_equal "paid", order.reload.status
  end

  test "admin can set and clear an order's additional cost without touching the status" do
    sign_in User.create!(email: "admin@example.com", password: "password123", admin: true)
    order = Order.create!(email: @email, status: "paid")

    { "12,50" => 1250, "" => 0 }.each do |input, cents|
      patch order_url(order), params: { order: { additional_cost_euros: input } }

      assert_redirected_to dashboard_order_path(order)
      assert_equal [ cents, "paid" ], order.reload.values_at(:additional_cost, :status)
    end
  end

  test "an unreadable additional cost is refused with a message" do
    sign_in User.create!(email: "admin@example.com", password: "password123", admin: true)
    order = Order.create!(email: @email, status: "paid", additional_cost: 700)

    patch order_url(order), params: { order: { additional_cost_euros: "abc" } }

    assert_redirected_to dashboard_order_path(order)
    assert_equal "Additional cost must be an amount between €0 and €1,000,000, like 12.99.", flash[:alert]
    assert_equal 700, order.reload.additional_cost
  end

  # ---------------------------------------------------------------
  # DELETE /orders/:id (destroy) — admin only
  # ---------------------------------------------------------------

  test "destroy redirects unauthenticated visitors to sign in" do
    order = Order.create!(email: @email)

    delete order_url(order)

    assert_redirected_to new_user_session_path
    assert Order.exists?(order.id)
  end

  test "admin can destroy an order" do
    sign_in User.create!(email: "admin@example.com", password: "password123", admin: true)
    order = Order.create!(email: @email)

    assert_difference "Order.count", -1 do
      delete order_url(order)
    end

    assert_redirected_to dashboard_orders_path
  end

  # ---------------------------------------------------------------
  # GET /orders/export
  # ---------------------------------------------------------------

  def exported(params = {})
    get export_orders_url, params: params
    assert_response :ok
    assert_equal "text/csv", response.media_type
    CSV.parse(response.body.dup.force_encoding("UTF-8").delete_prefix("\uFEFF"))
  end

  def order_on(time, email: "buyer@example.com", **attributes)
    Order.create!(email: email, created_at: Time.zone.parse(time), **attributes).tap do |order|
      order.order_items.create!(product: @product, variant: @variant, quantity: 1, price: 128_450)
    end
  end

  test "the export is only for the admin" do
    get export_orders_url
    assert_redirected_to new_user_session_path

    sign_in User.create!(email: "user@example.com", password: "password123")
    get export_orders_url
    assert_redirected_to root_path
  end

  test "exports every order, oldest first, with the same columns as the copied row" do
    sign_in User.create!(email: "admin@example.com", password: "password123", admin: true)
    order_on("2026-09-02 10:00", status: "refunded")
    first = order_on("2024-02-29 10:00", email: "=evil@example.com", status: "paid", stripe_fee: 450, additional_cost: 10_000, contact_information: "+handle")
    Order.create!(email: "empty@example.com", created_at: Time.zone.parse("2026-09-03"))

    rows = exported

    assert_equal [ "Order", "E-mail", "Product", "Variant", "Status", "Total (EUR)", "After fees and costs (EUR)", "Date", "Contact" ], rows[0]
    assert_equal [ first.public_id, "'=evil@example.com", "Test Product", "Basic", "paid", "1284.50", "1180.00", "2024-02-29", "'+handle" ], rows[1]
    assert_equal [ "refunded", "1284.50", nil, "2026-09-02" ], rows[2][4..7]
    assert_equal [ "pending", "0.00", nil, "2026-09-03" ], rows[3][4..7]
    assert_equal 4, rows.size
    assert_includes response.headers["Content-Disposition"], "orders-all-#{Date.current}.csv"
  end

  test "exports only the picked days, both included, in either direction" do
    sign_in User.create!(email: "admin@example.com", password: "password123", admin: true)
    [ "2026-08-31 23:59:59", "2026-09-01 00:00:00", "2026-09-30 23:59:59", "2026-10-01 00:00:00" ].each { |time| order_on(time) }

    [ { from: "2026-09-01", to: "2026-09-30" }, { from: "2026-09-30", to: "2026-09-01" } ].each do |range|
      assert_equal %w[2026-09-01 2026-09-30], exported(range).drop(1).map { |row| row[7] }
      assert_includes response.headers["Content-Disposition"], "orders-2026-09-01-to-2026-09-30.csv"
    end
    assert_equal %w[2026-10-01], exported(from: "2026-10-01").drop(1).map { |row| row[7] }
  end

  test "an unreadable export date goes back to the orders" do
    sign_in User.create!(email: "admin@example.com", password: "password123", admin: true)
    get export_orders_url(from: "2026-02-31", to: "2026-03-01")

    assert_redirected_to dashboard_orders_path
    assert_equal "Pick valid dates to export.", flash[:alert]
  end
end
