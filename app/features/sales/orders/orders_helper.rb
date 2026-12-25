require "csv"

module OrdersHelper
  ORDER_CSV_HEADERS = [ "Order", "E-mail", "Product", "Variant", "Status", "Total (EUR)", "After fees (EUR)", "Date", "Contact" ].freeze

  def orders_csv(orders)
    CSV.generate("\uFEFF", headers: ORDER_CSV_HEADERS, write_headers: true) do |csv|
      orders.each do |order|
        item  = order.order_items.first
        total = order.order_items.sum { |line| line.price.to_i * line.quantity.to_i }
        csv << [
          order.public_id,
          excel_cell(order.email),
          excel_cell(item&.product&.title),
          excel_cell(item&.variant&.title),
          order.status,
          format("%.2f", total / 100.0),
          (format("%.2f", (total - order.stripe_fee) / 100.0) if order.stripe_fee),
          order.created_at.in_time_zone.strftime("%Y-%m-%d"),
          excel_cell(order.contact_information)
        ]
      end
    end
  end
end
