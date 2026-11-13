require "stripe"

class OrdersController < ApplicationController
    before_action :honeypot_check, only: [:create]
    before_action :load_checkout, only: [:create]
    before_action :authenticate_admin!, only: [ :update, :destroy ]

    # --- Checkout (public) ---

    def create
        # One transaction: if the order or its item can't be saved, the discount use
        # taken by redeem_code is rolled back with them (no lost use, no empty order).
        ActiveRecord::Base.transaction do
            discount = Discount.redeem_code(params[:code], @product.game_name)

            @order = Order.create!(
                email: @email,
                contact_information: @contact_information,
                discount: discount,
                discount_percentage: discount&.percentage.to_i
            )

            discounted_price = @variant.price * (100 - @order.discount_percentage) / 100.0
            OrderItem.create!(
                order_id: @order.id,
                product_id: @variant.product_id,
                variant_id: @variant.id,
                quantity: @quantity,
                price: discounted_price.round,
            )
        end

        line_items = @order.order_items.map do |item|
            {
                quantity: item.quantity,
                price_data: {
                    currency: "eur",
                    unit_amount: item.price,
                    product_data: { name: "#{@product.title} (#{@variant.title})" }
                }
            }
        end

        stripe_session = Stripe::Checkout::Session.create(
            mode: "payment",
            line_items: line_items,
            customer_email: @email,
            client_reference_id: @order.id.to_s,
            success_url: instructions_url,
            cancel_url: cancel_stripe_checkout_order_url(public_id: @order.public_id),
            # Stripe's minimum - abandoned checkouts expire in 30 min instead of 24 h
            expires_at: 30.minutes.from_now.to_i
        )

        @order.update!(stripe_session_id: stripe_session.id)
        redirect_to stripe_session.url, allow_other_host: true

    # Stripe's message can expose API/account details. Keeping in the logs only.
    rescue Stripe::StripeError => e
        @order&.destroy
        Rails.logger.error("Stripe error: #{e.class}: #{e.message}")
        redirect_to game_products_path(@product.game_name), alert: "Payment could not be started. Please try again in a moment."
    # The transaction above already rolled back the order and the discount use.
    rescue ActiveRecord::RecordInvalid => e
        Rails.logger.error("Checkout could not be saved: #{e.message}")
        redirect_to game_products_path(@product.game_name), alert: "Payment could not be started. Please try again in a moment."
    end

    # Close the session before deleting, otherwise a customer could go Back
    # and pay for an order we'd already deleted.
    def cancel_stripe_checkout
        @order = Order.find_by!(public_id: params[:public_id])

        if @order.status == "pending"
            # The product may have been deleted since the checkout started.
            game_name = @order.order_items.first&.product&.game_name
            back_to = game_name ? game_products_path(game_name) : root_path

            case @order.close_stripe_session
            when :paid
                redirect_to instructions_url
                return
            when :closed
                @order.destroy_if_pending
            end
            # :unknown (Stripe unreachable) keeps the order: if they still pay, the webhook
            # finds it; if not, the session's own expiry webhook deletes it.
            redirect_to back_to, alert: "Payment was cancelled"
        else
            redirect_to instructions_url
        end
    end

    # --- Admin ---
    # Statuses: pending, paid, refunded (Order::STATUSES).

    def update
        @order = Order.find(params[:id])
        @order.update!(update_params)
        redirect_to dashboard_order_path(@order)
    end

    def destroy
        @order = Order.find(params[:id])
        @order.destroy
        redirect_to dashboard_orders_path
    end

    private

    # --- Checkout helpers ---

    def load_checkout
        valid = params[:email].to_s.match?(URI::MailTo::EMAIL_REGEXP) &&
            params[:email].to_s.length <= Order::EMAIL_MAX_LENGTH &&
            params[:contact_information].to_s.length <= Order::CONTACT_MAX_LENGTH &&
            params[:variant_id].present? && params[:quantity].present?
        return redirect_to(root_path, alert: "Wrong inputs") unless valid

        @variant = Variant.includes(:product).find_by(id: params[:variant_id].to_i)
        return redirect_to(root_path, alert: "Invalid product") unless @variant

        @quantity = params[:quantity].to_i
        # Current implementation allows quantity only as one
        return redirect_to(root_path, alert: "Invalid quantity") if @quantity != 1

        @product = @variant.product
        # Variant ids are sequential, so the id alone proves nothing: only sell what the
        # storefront shows. A hidden product looks the same as an unknown one.
        return redirect_to(root_path, alert: "Invalid product") unless @product.live? && @variant.price.to_i > 0
        unless @variant.stock.to_i > 0
            return redirect_to(game_product_path(@product.game_name, @product), alert: "Sorry, this option is sold out.")
        end

        @contact_information = params[:contact_information].to_s.presence
        @email               = params[:email].to_s
    end

    # --- Params ---

    def update_params
        params.expect(order: [ :status ])
    end
end
