class StripeFeeJob < ApplicationJob
  class FeeNotReady < StandardError; end

  queue_as :default
  retry_on FeeNotReady, Stripe::StripeError, wait: :polynomially_longer, attempts: 10
  discard_on ActiveJob::DeserializationError

  def perform(order)
    return if order.stripe_fee || order.stripe_session_id.blank?

    session = Stripe::Checkout::Session.retrieve(
      { id: order.stripe_session_id, expand: [ "payment_intent.latest_charge.balance_transaction" ] }
    )
    transaction = session.payment_intent&.latest_charge&.balance_transaction
    raise FeeNotReady, "no balance transaction yet for order #{order.public_id}" unless transaction

    if transaction.currency.casecmp?("eur")
      order.update_columns(stripe_fee: transaction.fee)
    else
      Rails.logger.error("[Stripe] fee for order #{order.public_id} is in #{transaction.currency}, not eur; not saved")
    end
  end
end
