class ToSelfMailer < ApplicationMailer
    OWNER_EMAIL = "dokkanriftmanagement@tuta.com"

    def mail_self(order)
        @order = order
        @email = OWNER_EMAIL

        @price = @order.order_items.first.price / 100.0
        mail(to: @email, subject: "Order received, #{@price} EUR")
    end

    # A Stripe checkout was paid but no order matches its session (e.g. deleted
    # before the customer paid). Needs a manual refund or fulfillment.
    def unmatched_payment(session_id, customer_email = nil, amount_total = nil, currency = nil)
        @session_id = session_id
        @customer_email = customer_email
        @amount = amount_total
        @currency = currency.to_s.upcase.presence || "EUR"

        mail(to: OWNER_EMAIL, subject: "ACTION NEEDED: payment without an order (#{@session_id})")
    end

    # Stripe charged something other than the order's total (amount or currency),
    # so the webhook delivered nothing. Needs a manual check: refund or fulfill.
    def payment_mismatch(order, amount_paid = nil, currency = nil)
        @order = order
        @expected = order.order_items.sum("price * quantity")
        @amount_paid = amount_paid
        @currency = currency.to_s.upcase.presence || "unknown currency"

        mail(to: OWNER_EMAIL, subject: "ACTION NEEDED: payment does not match order #{@order.public_id}")
    end

    # A serial product was paid but its variant had no available serial left
    # (e.g. two buyers took the last code at once). The customer was told the
    # code follows manually.
    def missing_serial(order)
        @order = order
        @item = order.order_items.first

        mail(to: OWNER_EMAIL, subject: "ACTION NEEDED: no serial left for order #{@order.public_id}")
    end
end
