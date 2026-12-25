class OrdersService
    class << self
        def place(variant:, email:, contact_information:, code:)
            ActiveRecord::Base.transaction do
                discount = Discount.redeem_code(code, variant.product.game_name) unless variant.product.on_sale?

                order = Order.create!(
                    email: email,
                    contact_information: contact_information,
                    discount: discount,
                    discount_percentage: discount&.percentage.to_i
                )

                discounted_price = variant.sale_price * (100 - order.discount_percentage) / 100.0
                OrderItem.create!(
                    order_id: order.id,
                    product_id: variant.product_id,
                    variant_id: variant.id,
                    quantity: 1,
                    price: discounted_price.round
                )

                order
            end
        end

        def start_payment(order, success_url:, cancel_url:)
            session = Stripe::Checkout::Session.create(
                mode: "payment",
                line_items: line_items(order),
                customer_email: order.email,
                client_reference_id: order.id.to_s,
                success_url: success_url,
                cancel_url: cancel_url,
                expires_at: 30.minutes.from_now.to_i
            )

            order.update!(stripe_session_id: session.id)
            session.url
        rescue Stripe::StripeError
            order.destroy
            raise
        end

        def cancel(order)
            result = close_stripe_session(order)
            order.destroy_if_pending if result == :closed
            result
        end

        def fulfill(order)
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
            StripeFeeJob.perform_later(order)
            true
        end

        private

        def line_items(order)
            order.order_items.includes(variant: :product).map do |item|
                {
                    quantity: item.quantity,
                    price_data: {
                        currency: "eur",
                        unit_amount: item.price,
                        product_data: { name: "#{item.variant.product.title} (#{item.variant.title})" }
                    }
                }
            end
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

        def close_stripe_session(order)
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

        def log_stripe_error(order, error)
            Rails.logger.error("Stripe error closing #{order.stripe_session_id}: #{error.class}: #{error.message}")
        end
    end
end
