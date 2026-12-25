require "stripe"

class OrdersController < ApplicationController
    before_action :honeypot_check, only: [:create]
    before_action :validate_checkout, only: [:create]
    before_action :authenticate_admin!, only: [ :update, :destroy, :export ]

    def create
        order = OrdersService.place(variant: @variant, email: @email,
                                    contact_information: @contact_information, code: params[:code])
        payment_url = OrdersService.start_payment(order,
            success_url: instructions_url,
            cancel_url: cancel_stripe_checkout_order_url(public_id: order.public_id))
        redirect_to payment_url, allow_other_host: true
    rescue Stripe::StripeError, ActiveRecord::RecordInvalid => e
        Rails.logger.error("Checkout failed: #{e.class}: #{e.message}")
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

            return redirect_to(instructions_url) if OrdersService.cancel(@order) == :paid

            # :unknown (Stripe unreachable) keeps the order: if they still pay, the webhook
            # finds it; if not, the session's own expiry webhook deletes it.
            redirect_to back_to, alert: "Payment was cancelled"
        else
            redirect_to instructions_url
        end
    end

    def update
        @order = Order.find(params[:id])
        if @order.update(update_params)
            redirect_to dashboard_order_path(@order)
        else
            redirect_to dashboard_order_path(@order), alert: "#{@order.errors.full_messages.to_sentence}."
        end
    end

    def destroy
        @order = Order.find(params[:id])
        @order.destroy
        redirect_to dashboard_orders_path
    end

    def export
        from, to = [ params[:from], params[:to] ].map { |value| Date.iso8601(value.to_s) if value.present? }
        from, to = to, from if from && to && from > to
        orders = Order.placed_between(from, to).includes(order_items: [ :product, :variant ]).order(:created_at, :id)
        range  = from || to ? [ from || "start", "to", to || Date.current ].join("-") : "all-#{Date.current}"

        send_data helpers.orders_csv(orders), filename: "orders-#{range}.csv", type: "text/csv"
    rescue Date::Error
        redirect_to dashboard_orders_path, alert: "Pick valid dates to export."
    end

    private

    def validate_checkout
        valid = params[:email].to_s.match?(URI::MailTo::EMAIL_REGEXP) &&
            params[:email].to_s.length <= Order::EMAIL_MAX_LENGTH &&
            params[:contact_information].to_s.length <= Order::CONTACT_MAX_LENGTH &&
            params[:variant_id].present? && params[:quantity].present?
        return redirect_to(root_path, alert: "Wrong inputs") unless valid

        @variant = Variant.includes(:product).find_by(id: params[:variant_id].to_i)
        return redirect_to(root_path, alert: "Invalid product") unless @variant

        # Current implementation allows quantity only as one
        return redirect_to(root_path, alert: "Invalid quantity") if params[:quantity].to_i != 1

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

    def update_params
        params.expect(order: [ :status, :additional_cost_euros ])
    end
end
