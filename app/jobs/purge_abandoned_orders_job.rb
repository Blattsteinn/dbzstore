# Safety net for pending orders whose checkout was never paid or cancelled and whose
# checkout.session.expired webhook never arrived. Runs hourly (config/recurring.yml).
class PurgeAbandonedOrdersJob < ApplicationJob
  queue_as :default

  # Past Stripe's 24 h maximum session lifetime, so the checkout can no longer be
  # paid — destroying the order can't strand a payment. (New sessions expire after 30 min.)
  ABANDONED_AFTER = 25.hours

  def perform
    purged = 0
    # destroy (not delete_all) so Order#after_destroy gives discount uses back
    Order.where(status: "pending").where(created_at: ...ABANDONED_AFTER.ago).find_each do |order|
      purged += 1 if order.destroy_if_pending
    end

    DashboardController.invalidate_stats! if purged.positive?
    Rails.logger.info("[PurgeAbandonedOrdersJob] purged #{purged} pending orders") if purged.positive?
  end
end
