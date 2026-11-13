class StripeWebhooksController < ApplicationController
  skip_before_action :verify_authenticity_token

  def create
    event = verified_event or return

    case event.type
    when "checkout.session.completed"               then checkout_completed(event.data.object)
    when "checkout.session.async_payment_succeeded" then fulfill(event.data.object)
    when "checkout.session.async_payment_failed"    then checkout_expired(event.data.object)
    when "checkout.session.expired"                 then checkout_expired(event.data.object)
    end

    render plain: "OK", status: :ok
  end

  private

  # --- Signature ---

  # The Stripe event, or nil after rendering 400 for a bad payload/signature.
  def verified_event
    Stripe::Webhook.construct_event(
      request.body.read,
      request.env["HTTP_STRIPE_SIGNATURE"],
      ENV["STRIPE_WEBHOOK_SECRET"]
    )
  rescue JSON::ParserError
    render plain: "Invalid payload", status: :bad_request and return
  rescue Stripe::SignatureVerificationError
    render plain: "Invalid signature", status: :bad_request and return
  end

  # --- Event handlers ---

  # "completed" means the checkout finished, not that the money arrived: a delayed
  # payment method (bank debit/transfer) completes with payment_status "unpaid" and
  # reports the result later as async_payment_succeeded / async_payment_failed.
  def checkout_completed(session)
    if session.payment_status == "paid"
      fulfill(session)
    else
      Rails.logger.info("[Stripe] #{session.id} completed with payment_status=#{session.payment_status}; waiting for the payment")
    end
  end

  # Payment confirmed: deliver. The order's discount code use was already taken at
  # checkout (Discount.redeem_code).
  def fulfill(session)
    order = Order.find_by(stripe_session_id: session.id)
    return report_unmatched_payment(session) unless order
    warn_if_amount_differs(order, session) if order.status == "pending"

    discount, serial, deliverables = order.fulfill!
    return unless discount # duplicate delivery — already processed

    send_purchase_emails(order, discount, serial, deliverables)
  end

  # Sanity check only - it never holds a delivery back. The session is created by us
  # with the order's price, so a difference would mean a bug or a Stripe-side setting,
  # and the owner should hear about it. With Adaptive Pricing the customer pays in a
  # local currency, but amount_total / currency stay in ours (EUR); the local figures
  # are in session.presentment_details.
  def warn_if_amount_differs(order, session)
    expected = order.order_items.sum("price * quantity")
    return if session.amount_total == expected && session.currency.to_s.casecmp?("eur")

    Rails.logger.error(
      "[Stripe] #{session.id} paid #{session.amount_total.inspect} #{session.currency.inspect}, " \
      "order #{order.public_id} expects #{expected} eur")
    ToSelfMailer.payment_mismatch(order, session.amount_total, session.currency.to_s).deliver_later
  end

  # Also used for async_payment_failed: the delayed payment didn't arrive.
  def checkout_expired(session)
    Order.find_by(stripe_session_id: session.id)&.destroy_if_pending
  end

  # --- Notifications ---

  # Money was taken but we have no order for it — tell the owner so it can be
  # fulfilled or refunded from the Stripe dashboard instead of going unnoticed.
  def report_unmatched_payment(session)
    Rails.logger.error("[Stripe] checkout.session.completed with no matching order: #{session.id}")
    # Plain values only: deliver_later can't serialize a Stripe object.
    ToSelfMailer.unmatched_payment(
      session.id,
      session.try(:customer_details).try(:email) || session.try(:customer_email),
      session.try(:amount_total),
      session.try(:currency)
    ).deliver_later
  end

  def send_purchase_emails(order, discount, serial, deliverables)
    case deliverables
    when "serial"
      PurchaseSuccessMailerSerial.successful_purchase(order, discount, serial).deliver_later
      ToSelfMailer.missing_serial(order).deliver_later unless serial
    when "static"
      PurchaseSuccessMailerStatic.successful_purchase(order, discount).deliver_later
    end
    ToSelfMailer.mail_self(order).deliver_later
  end
end
