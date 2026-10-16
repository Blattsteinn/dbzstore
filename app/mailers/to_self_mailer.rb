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
end
