class OrdersService
    def self.cancel(order)
        result = close_stripe_session(order)
        order.destroy_if_pending if result == :closed
        result
    end

    def self.close_stripe_session(order)
        return :closed if order.stripe_session_id.blank?

        Stripe::Checkout::Session.expire(order.stripe_session_id)
        :closed
    rescue Stripe::InvalidRequestError
        begin
            Stripe::Checkout::Session.retrieve(order.stripe_session_id).status == "complete" ? :paid : :closed
        rescue Stripe::StripeError => e
            log_stripe_error(order, e)
            :unknown
        end
    rescue Stripe::StripeError => e
        log_stripe_error(order, e)
        :unknown
    end
    private_class_method :close_stripe_session

    def self.log_stripe_error(order, error)
        Rails.logger.error("Stripe error closing #{order.stripe_session_id}: #{error.class}: #{error.message}")
    end
    private_class_method :log_stripe_error
end
