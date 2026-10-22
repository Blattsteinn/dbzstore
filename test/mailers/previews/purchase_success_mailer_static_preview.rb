# Preview all emails at http://localhost:3000/rails/mailers/purchase_success_mailer_static
class PurchaseSuccessMailerStaticPreview < ActionMailer::Preview
    def successful_purchase
    order = Order.joins(order_items: [:product, :variant]).last || Order.new(public_id: "DEMO-XXXX")
    discount = Discount.new(code: "DEMO20OFF", amount: 1, remaining: 1, percentage: 20,
                            game_name: "dokkan", expires_at: 3.months.from_now)
    PurchaseSuccessMailerStatic.successful_purchase(order, discount)
  end
end
