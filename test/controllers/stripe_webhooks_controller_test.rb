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

  def completed_event
    object = Struct.new(:id).new(@order.stripe_session_id)
    data = Struct.new(:object).new(object)
    Struct.new(:type, :data).new("checkout.session.completed", data)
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
    # The code's use was taken at checkout (OrdersController#set_discount), not here.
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
      @order.update!(status: "delivered")

      assert_no_enqueued_emails do
        assert_no_difference ["Discount.count", -> { @variant.reload.stock }] do
          post stripe_webhooks_url
        end
      end
    end

    assert_response :success
    assert_equal "delivered", @order.reload.status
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
    session = Struct.new(:id, :customer_email, :amount_total, :currency).new("cs_webhook_test", "lost@example.com", 900, "eur")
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
end
