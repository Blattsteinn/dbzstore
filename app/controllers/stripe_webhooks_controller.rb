class StripeWebhooksController < ApplicationController
  skip_before_action :verify_authenticity_token

  def create
    event = verified_event or return

    case event.type
    when "checkout.session.completed" then checkout_completed(event.data.object)
    when "checkout.session.expired"   then checkout_expired(event.data.object)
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

  # The order's discount code use was already taken at checkout (Discount.redeem_code).
  def checkout_completed(session)
    order = Order.find_by(stripe_session_id: session.id)
    return report_unmatched_payment(session) unless order

    discount, serial, deliverables = order.fulfill!
    return unless discount # duplicate delivery — already processed

    send_purchase_emails(order, discount, serial, deliverables)
  end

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
