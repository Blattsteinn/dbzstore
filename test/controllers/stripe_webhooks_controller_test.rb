require "test_helper"
require "minitest/mock"

class StripeWebhooksControllerTest < ActionDispatch::IntegrationTest
  setup do
    @product = Product.create!(
      title: "Webhook Product", visibility: "live", game_name: "dokkan",
      deliverables: "static", payment_type: "stripe"
    )
    @variant = Variant.create!(product: @product, title: "Basic", price: 1000, stock: 5)
    @discount = Discount.create!(code: "WELCOME", amount: 5, percentage: 10, remaining: 2)
    @order = Order.create!(email: "buyer@example.com", status: "pending",
                           stripe_session_id: "cs_webhook_test", discount: @discount)
    @order.order_items.create!(product: @product, variant: @variant, quantity: 1, price: 900)
  end

  # A Stripe event for the order's session. Defaults: paid in full, in EUR.
  def session_event(type, payment_status: "paid", amount_total: 900, currency: "eur")
    object = Struct.new(:id, :payment_status, :amount_total, :currency)
                   .new(@order.stripe_session_id, payment_status, amount_total, currency)
    Struct.new(:type, :data).new(type, Struct.new(:object).new(object))
  end

  def completed_event(**session)
    session_event("checkout.session.completed", **session)
  end

  test "a completed checkout that is not paid yet delivers nothing" do
    make_serial_product(%w[CODE])

    Stripe::Webhook.stub :construct_event, completed_event(payment_status: "unpaid") do
      assert_no_enqueued_emails do
        assert_no_difference ["Discount.count", -> { @variant.serials.available.count }] do
          post stripe_webhooks_url
        end
      end
    end

    assert_response :ok
    assert_equal "pending", @order.reload.status
  end

  test "async_payment_succeeded fulfils the order" do
    Stripe::Webhook.stub :construct_event, session_event("checkout.session.async_payment_succeeded") do
      assert_enqueued_emails 2 do
        assert_difference -> { @variant.reload.stock }, -1 do
          post stripe_webhooks_url
        end
      end
    end

    assert @order.reload.paid?
  end

  test "async_payment_failed destroys the pending order and gives the discount use back" do
    Stripe::Webhook.stub :construct_event, session_event("checkout.session.async_payment_failed", payment_status: "unpaid") do
      assert_difference "Order.count", -1 do
        assert_difference -> { @discount.reload.remaining }, 1 do
          post stripe_webhooks_url
        end
      end
    end

    assert_response :ok
  end

  test "a payment for a different amount is still delivered, and the owner is told" do
    Stripe::Webhook.stub :construct_event, completed_event(amount_total: 100) do
      assert_enqueued_email_with ToSelfMailer, :payment_mismatch, args: [@order, 100, "eur"] do
        assert_difference -> { @variant.reload.stock }, -1 do
          post stripe_webhooks_url
        end
      end
    end

    assert_response :ok
    assert @order.reload.paid?
    assert_includes enqueued_mails, ["PurchaseSuccessMailerStatic", "successful_purchase"]
  end

  test "a payment reported in another currency is still delivered, and the owner is told" do
    Stripe::Webhook.stub :construct_event, completed_event(currency: "usd") do
      assert_enqueued_email_with ToSelfMailer, :payment_mismatch, args: [@order, 900, "usd"] do
        post stripe_webhooks_url
      end
    end

    assert @order.reload.paid?
  end

  test "a matching payment sends no mismatch email" do
    Stripe::Webhook.stub :construct_event, completed_event do
      post stripe_webhooks_url
    end

    assert_not_includes enqueued_mails, ["ToSelfMailer", "payment_mismatch"]
  end

  test "completed checkout marks order paid, decrements stock, enqueues mailers" do
    Stripe::Webhook.stub :construct_event, completed_event do
      assert_enqueued_emails 2 do
        assert_difference -> { @variant.reload.stock }, -1 do
          post stripe_webhooks_url
        end
      end
    end

    assert_response :ok
    assert @order.reload.paid?
    # The code's use was taken at checkout (Discount.redeem_code), not here.
    assert_equal 2, @discount.reload.remaining

    # The thank-you code is locked to the purchased game and expires in 3 months.
    generated = Discount.order(:id).last
    assert_equal "dokkan", generated.game_name
    assert_in_delta 3.months.from_now, generated.expires_at, 5.seconds
  end

  # [mailer, action] of every email enqueued so far.
  def enqueued_mails
    enqueued_jobs.select { |job| job[:job] == ActionMailer::MailDeliveryJob }.map { |job| job[:args].first(2) }
  end

  def make_serial_product(codes)
    @product.update!(deliverables: "serial", variants_attributes: [{ id: @variant.id, new_serial_codes: codes.join("\n") }])
    @variant.reload
  end

  test "a static product gets the static purchase email" do
    Stripe::Webhook.stub :construct_event, completed_event do
      post stripe_webhooks_url
    end

    assert_includes enqueued_mails, ["PurchaseSuccessMailerStatic", "successful_purchase"]
    assert_not_includes enqueued_mails, ["PurchaseSuccessMailerSerial", "successful_purchase"]
  end

  test "a serial product claims the oldest available serial and emails it" do
    make_serial_product(%w[OLDEST NEWER])
    oldest, newer = @variant.serials.oldest_first.to_a
    item = @order.order_items.first

    Stripe::Webhook.stub :construct_event, completed_event do
      assert_enqueued_email_with PurchaseSuccessMailerSerial, :successful_purchase, args: ->(args) { args.last == oldest } do
        post stripe_webhooks_url
      end
    end

    assert_response :ok
    assert @order.reload.paid?
    assert_not oldest.reload.available?
    assert_equal item, oldest.order_item
    assert newer.reload.available?
    assert_nil newer.order_item
    assert_equal 1, @variant.reload.stock
    assert_includes enqueued_mails, ["ToSelfMailer", "mail_self"]
    assert_not_includes enqueued_mails, ["PurchaseSuccessMailerStatic", "successful_purchase"]
  end

  test "a serial product with no serial left still gets paid and alerts the owner" do
    make_serial_product([])

    Stripe::Webhook.stub :construct_event, completed_event do
      assert_enqueued_email_with PurchaseSuccessMailerSerial, :successful_purchase, args: ->(args) { args.last.nil? } do
        assert_enqueued_email_with ToSelfMailer, :missing_serial, args: [@order] do
          post stripe_webhooks_url
        end
      end
    end

    assert @order.reload.paid?
    assert_equal 0, @variant.reload.stock
  end

  test "the NOCODE test serial is used up but sends the without-code email" do
    make_serial_product(%w[NOCODE REAL])
    test_serial = @variant.serials.find_by!(code: "NOCODE")

    Stripe::Webhook.stub :construct_event, completed_event do
      assert_enqueued_email_with PurchaseSuccessMailerSerial, :successful_purchase, args: ->(args) { args.last.nil? } do
        assert_enqueued_email_with ToSelfMailer, :missing_serial, args: [@order] do
          post stripe_webhooks_url
        end
      end
    end

    assert_not test_serial.reload.available?
    assert_equal @order.order_items.first, test_serial.order_item
    assert @variant.serials.find_by!(code: "REAL").available?
  end

  test "a duplicate completed event does not claim a second serial" do
    make_serial_product(%w[FIRST SECOND])

    Stripe::Webhook.stub :construct_event, completed_event do
      post stripe_webhooks_url
      assert_no_difference -> { @variant.serials.available.count } do
        post stripe_webhooks_url
      end
    end

    assert_equal 1, @variant.serials.available.count
  end

  test "completed checkout never decrements stock below zero" do
    @variant.update!(stock: 0)

    Stripe::Webhook.stub :construct_event, completed_event do
      assert_enqueued_emails 2 do
        post stripe_webhooks_url
      end
    end

    assert_response :ok
    assert @order.reload.paid?
    assert_equal 0, @variant.reload.stock
  end

  test "a duplicate completed event does not re-process an already paid order" do
    Stripe::Webhook.stub :construct_event, completed_event do
      post stripe_webhooks_url

      assert_no_enqueued_emails do
        assert_no_difference ["Discount.count", -> { @variant.reload.stock }] do
          post stripe_webhooks_url
        end
      end
    end

    assert_response :success
    assert_equal "paid", @order.reload.status
  end

  test "completed event for a refunded order leaves it refunded" do
    @order.update!(status: "refunded")

    Stripe::Webhook.stub :construct_event, completed_event do
      assert_no_enqueued_emails do
        assert_no_difference ["Discount.count", -> { @variant.reload.stock }] do
          post stripe_webhooks_url
        end
      end
    end

    assert_equal "refunded", @order.reload.status
  end

  test "completed checkout without a matching order alerts the owner" do
    @order.destroy
    session = Struct.new(:id, :payment_status, :customer_email, :amount_total, :currency)
                    .new("cs_webhook_test", "paid", "lost@example.com", 900, "eur")
    event = Struct.new(:type, :data).new("checkout.session.completed", Struct.new(:object).new(session))

    Stripe::Webhook.stub :construct_event, event do
      assert_enqueued_email_with ToSelfMailer, :unmatched_payment, args: ["cs_webhook_test", "lost@example.com", 900, "eur"] do
        post stripe_webhooks_url
      end
    end

    assert_response :ok
  end

  test "expired checkout gives the reserved discount use back" do
    expired = Struct.new(:type, :data).new(
      "checkout.session.expired",
      Struct.new(:object).new(Struct.new(:id).new(@order.stripe_session_id)))

    Stripe::Webhook.stub :construct_event, expired do
      assert_difference -> { @discount.reload.remaining }, 1 do
        post stripe_webhooks_url
      end
    end
  end

  test "expired checkout destroys the pending order" do
    expired = Struct.new(:type, :data).new(
      "checkout.session.expired",
      Struct.new(:object).new(Struct.new(:id).new(@order.stripe_session_id)))

    Stripe::Webhook.stub :construct_event, expired do
      assert_difference "Order.count", -1 do
        post stripe_webhooks_url
      end
    end

    assert_response :ok
  end
  # ---------------------------------------------------------------
  # Signature and unknown events
  # ---------------------------------------------------------------

  test "a request without a valid Stripe signature is rejected and changes nothing" do
    payload = { id: "evt_1", type: "checkout.session.completed",
                data: { object: { id: @order.stripe_session_id, payment_status: "paid" } } }.to_json

    assert_no_enqueued_emails do
      post stripe_webhooks_url, params: payload, headers: { "CONTENT_TYPE" => "application/json" }
      assert_response :bad_request
      assert_equal "Invalid signature", response.body

      post stripe_webhooks_url, params: payload,
                                headers: { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => "t=1,v1=forged" }
      assert_response :bad_request
    end

    assert_equal "pending", @order.reload.status
  end

  test "a correctly signed event is accepted" do
    secret = "whsec_test_secret"
    payload = { id: "evt_1", object: "event", type: "checkout.session.expired",
                data: { object: { id: @order.stripe_session_id, object: "checkout.session" } } }.to_json
    timestamp = Time.now.to_i
    signature = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{timestamp}.#{payload}")

    original = ENV["STRIPE_WEBHOOK_SECRET"]
    ENV["STRIPE_WEBHOOK_SECRET"] = secret
    begin
      assert_difference "Order.count", -1 do
        post stripe_webhooks_url, params: payload,
                                  headers: { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => "t=#{timestamp},v1=#{signature}" }
      end
    ensure
      ENV["STRIPE_WEBHOOK_SECRET"] = original
    end

    assert_response :ok
  end

  test "an unreadable payload is rejected" do
    Stripe::Webhook.stub :construct_event, ->(*) { raise JSON::ParserError, "bad" } do
      post stripe_webhooks_url
    end

    assert_response :bad_request
    assert_equal "Invalid payload", response.body
  end

  test "an event type we don't handle is acknowledged and ignored" do
    Stripe::Webhook.stub :construct_event, session_event("payment_intent.succeeded") do
      assert_no_enqueued_emails do
        post stripe_webhooks_url
      end
    end

    assert_response :ok
    assert_equal "pending", @order.reload.status
  end

  test "an expired or failed checkout for an unknown session is acknowledged" do
    @order.destroy

    %w[checkout.session.expired checkout.session.async_payment_failed].each do |type|
      Stripe::Webhook.stub :construct_event, session_event(type) do
        post stripe_webhooks_url
      end
      assert_response :ok
    end
  end
end
