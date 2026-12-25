require "csv"

module OrdersHelper
  ORDER_CSV_HEADERS = [ "Order", "E-mail", "Product", "Variant", "Status", "Total (EUR)", "After fees and costs (EUR)", "Date", "Contact" ].freeze

  def orders_csv(orders)
    CSV.generate("\uFEFF", headers: ORDER_CSV_HEADERS, write_headers: true) do |csv|
      orders.each do |order|
        item  = order.order_items.first
        net   = order.net_total
        csv << [
          order.public_id,
          excel_cell(order.email),
          excel_cell(item&.product&.title),
          excel_cell(item&.variant&.title),
          order.status,
          format("%.2f", order.total / 100.0),
          (format("%.2f", net / 100.0) if net),
          order.created_at.in_time_zone.strftime("%Y-%m-%d"),
          excel_cell(order.contact_information)
        ]
      end
    end
  end
end
