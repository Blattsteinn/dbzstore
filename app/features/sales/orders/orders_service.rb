class OrdersService
    def self.cancel(order)
        result = close_stripe_session(order)
        order.destroy_if_pending if result == :closed
        result
    end

    def self.fulfill(order)
        discount = nil
        deliverables = "static"
        serial = nil

        order.with_lock do
            next unless order.status == "pending"

            order.order_items.includes(variant: :product).find_each do |item|
                deliverables = item.variant.product.deliverables
                if item.variant.product.serial?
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

            discount = Discount.create!(
                code: SecureRandom.alphanumeric(10).upcase,
                amount: 1, remaining: 1, percentage: 20,
                game_name: order.order_items.first&.product&.game_name
            )
        end
        return false unless discount

        send_purchase_emails(order, discount, serial, deliverables)
        true
    end

    def self.send_purchase_emails(order, discount, serial, deliverables)
        case deliverables
        when "serial"
            PurchaseSuccessMailerSerial.successful_purchase(order, discount, serial).deliver_later
            ToSelfMailer.missing_serial(order).deliver_later unless serial
        when "static"
            PurchaseSuccessMailerStatic.successful_purchase(order, discount).deliver_later
        end
        ToSelfMailer.mail_self(order).deliver_later
    end
    private_class_method :send_purchase_emails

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
