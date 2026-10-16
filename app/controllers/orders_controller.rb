require "stripe"

class OrdersController < ApplicationController
    # pending, paid, processing, delivered, cancelled, refunded.
    before_action :honeypot_check, only: [:create]
    before_action :authenticate_admin!, only: [ :update, :destroy ]

    def create
        valid = params[:email].to_s.match?(URI::MailTo::EMAIL_REGEXP) &&
            params[:variant_id].present? &&
            params[:quantity].present?
        
        unless valid
            redirect_to products_path, alert: "Wrong inputs"
            return
        end

        # Not using Discord no more;
        @discord  = params[:discord]
        @email    = params[:email]
        @variant  = Variant.includes(:product).find_by(id: params[:variant_id].to_i)

        unless @variant
            redirect_to games_path, alert: "Invalid product"
            return
        end

        @product  = @variant.product
        @quantity = params[:quantity].to_i

        # Note: at current design quantity is always 1.
        # It sure does add more headache now, but it's easier to keep it 
        # that way if we ever want to make a cart or whatever functionality
        if @quantity != 1
            redirect_to games_path, alert: "Invalid quantity"
            return
        end

        # Takes one use of the code — keep this right before Order.create!
        @discount_id, @percentage = set_discount(params[:code], @product.game_name)


        # -- NOTE: We do not care about race conditions.
        # -- The volume of this website is not that huge for it to actually matter.
        @order = Order.create!(email: @email, discord: @discord,
                    discount_id: @discount_id, discount_percentage: @percentage)
        DashboardController.invalidate_stats!
        
        discount_multiplier = (100 - @percentage) / 100.0
        discounted_price =  @variant.price * discount_multiplier
        
        OrderItem.create!(
            order_id: @order.id,
            product_id: @variant.product_id,
            variant_id: @variant.id,
            quantity: @quantity,
            price: discounted_price.round,
        )

        # --- Set-up for Stripe ---
        line_items = @order.order_items.map do |item|
        {   quantity: item.quantity,
            price_data: { currency: "eur", unit_amount: item.price,
                        product_data: { name: @variant.product.title + " (#{@variant.title })"} } }
        end

        # === Stripe session thing ===
        stripe_session = Stripe::Checkout::Session.create(
            mode: "payment",
            line_items: line_items,
            customer_email: @email,
            client_reference_id: @order.id.to_s,
            success_url: instructions_url,
            cancel_url: cancel_stripe_checkout_order_url(public_id: @order.public_id),
            # Stripe's minimum. Abandoned checkouts expire (→ webhook destroys the
            # pending order and frees its discount use) in 30 min instead of 24 h.
            expires_at: 30.minutes.from_now.to_i
        )

        @order.update!(stripe_session_id: stripe_session.id)
        redirect_to stripe_session.url, allow_other_host: true

        rescue Stripe::StripeError => e
            @order&.destroy
            Rails.logger.error("Stripe error: #{e.class}: #{e.message}")
            # Stripe's message can expose API/account details — keep it in the log only.
            redirect_to game_products_path(@product.game_name), alert: "Payment could not be started. Please try again in a moment."
        end

    # DEFINED in stripe_session = Stripe::Checkout::Session.create (look above)
    #
    # Stripe's back link doesn't close the session — it stays payable until it
    # expires — so close it first. Otherwise a customer could go Back and pay
    # for an order we'd already deleted.
    def cancel_stripe_checkout
        @order = Order.find_by!(public_id: params[:public_id])

        if @order.status == "pending"
            product = @order.order_items.first.product

            case close_stripe_session(@order)
            when :paid
                # Paid (e.g. in another tab) before they hit Back; the webhook marks it paid.
                redirect_to instructions_url
                return
            when :closed
                @order.destroy_if_pending
                DashboardController.invalidate_stats!
            end
            # :unknown (Stripe unreachable) keeps the order: if they still pay, the webhook
            # finds it; if not, the session's own expiry webhook deletes it.
            redirect_to game_products_path(product.game_name), alert: "Payment was cancelled"
        else
            redirect_to instructions_url
        end
    end


    def update
        @order = Order.find(params[:id])
        @order.update!(update_params)
        DashboardController.invalidate_stats!
        redirect_to dashboard_order_path(@order)
    end

    def destroy
        @order = Order.find(params[:id])
        @order.destroy
        DashboardController.invalidate_stats!
        redirect_to dashboard_orders_path
    end

    private

    # :closed once the session can no longer be paid, :paid if it already was,
    # :unknown if Stripe couldn't be reached.
    def close_stripe_session(order)
        return :closed if order.stripe_session_id.blank?

        Stripe::Checkout::Session.expire(order.stripe_session_id)
        :closed
    rescue Stripe::InvalidRequestError
        # Only open sessions can be expired — this one is already complete or expired.
        begin
            Stripe::Checkout::Session.retrieve(order.stripe_session_id).status == "complete" ? :paid : :closed
        rescue Stripe::StripeError => e
            Rails.logger.error("Stripe error closing #{order.stripe_session_id}: #{e.class}: #{e.message}")
            :unknown
        end
    rescue Stripe::StripeError => e
        Rails.logger.error("Stripe error closing #{order.stripe_session_id}: #{e.class}: #{e.message}")
        :unknown
    end

    def update_params
        params.expect(order: [ :status ])
    end

    def order_params
     params.expect(order: [:product_id, :variant_id, :quantity, :price])
    end

    # Takes one use of the code now (atomically), so a single-use code can't be
    # spent on several checkouts at once. Order's after_destroy gives the use
    # back if this checkout is cancelled, expires, or Stripe fails.
    def set_discount(code, game_name)
        discount = Discount.find_by(code: code)
        return [nil, 0] if discount.nil?
        return [nil, 0] unless discount.valid_for_game?(game_name)
        return [nil, 0] unless discount.redeem!

        [discount.id, discount.percentage]
    end
end
