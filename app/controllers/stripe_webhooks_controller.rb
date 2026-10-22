class StripeWebhooksController < ApplicationController
  skip_before_action :verify_authenticity_token
  # skip_before_action :authenticate_user!

  def create
    payload    = request.body.read
    sig_header = request.env["HTTP_STRIPE_SIGNATURE"]

    begin
      event = Stripe::Webhook.construct_event(
        payload, sig_header,
        ENV["STRIPE_WEBHOOK_SECRET"]
      )
    rescue JSON::ParserError
      render plain: "Invalid payload", status: :bad_request and return
    rescue Stripe::SignatureVerificationError
      render plain: "Invalid signature", status: :bad_request and return
    end

    if event.type == "checkout.session.completed"
      order = Order.find_by(stripe_session_id: event.data.object.id)
      unless order
        # Money was taken but we have no order for it — tell the owner so it can be
        # fulfilled or refunded from the Stripe dashboard instead of going unnoticed.
        session = event.data.object
        Rails.logger.error("[Stripe] checkout.session.completed with no matching order: #{session.id}")
        # Plain values only: deliver_later can't serialize a Stripe object.
        ToSelfMailer.unmatched_payment(
          session.id,
          session.try(:customer_details).try(:email) || session.try(:customer_email),
          session.try(:amount_total),
          session.try(:currency)
        ).deliver_later
        render plain: "OK", status: :ok and return
      end

      # Stripe can deliver the same event more than once (even concurrently), so
      # lock the row and only process an order that is still pending — never one
      # the admin already moved to processing/delivered/refunded/cancelled.
      # The order's discount code use was already taken at checkout (OrdersController#set_discount).
      # Serial products: the oldest available code of the variant is claimed for
      # the item (quantity is always 1, so one serial per order).
      discount = nil
      serial_order = false
      serial = nil
      order.with_lock do
        next unless order.status == "pending"

        order.order_items.includes(variant: :product).find_each do |item|
          if item.variant.product.serial?
            serial_order = true
            serial = item.variant.claim_serial!(item)
            serial = nil if serial&.no_code_test?
            Rails.logger.warn("No serial left for variant ##{item.variant.id} (order #{order.public_id})") unless serial
          elsif item.variant.stock >= item.quantity
            item.variant.decrement!(:stock, item.quantity)
          else
            Rails.logger.warn(
              "Insufficient stock for variant ##{item.variant.id} " \
              "(stock: #{item.variant.stock}, needed: #{item.quantity})")
          end
        end
        order.update!(status: "paid")

        # The thank-you code is locked to the game just purchased and expires
        # three months from now (see Discount#default_expires_at).
        discount = Discount.create!(
          code: SecureRandom.alphanumeric(10).upcase,
          amount: 1, remaining: 1, percentage: 20,
          game_name: order.order_items.first&.product&.game_name
        )
      end
      return unless discount # duplicate delivery — already processed

      if serial_order
        PurchaseSuccessMailerSerial.successful_purchase(order, discount, serial).deliver_later
        ToSelfMailer.missing_serial(order).deliver_later unless serial
      else
        PurchaseSuccessMailerStatic.successful_purchase(order, discount).deliver_later
      end
      ToSelfMailer.mail_self(order).deliver_later

      # Dashboard aggregates are cached; drop them so the sale shows up promptly.
      DashboardController.invalidate_stats!

    elsif event.type == "checkout.session.expired"
      order = Order.find_by(stripe_session_id: event.data.object.id)
      return unless order
      order.destroy_if_pending
    end

    render plain: "OK", status: :ok
  end
end