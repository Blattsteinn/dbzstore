# Preview all emails at http://localhost:3000/rails/mailers/purchase_success_mailer_serial
class PurchaseSuccessMailerSerialPreview < ActionMailer::Preview
  def successful_purchase
    PurchaseSuccessMailerSerial.successful_purchase(demo_order, demo_discount, Serial.new(code: "DEMO-XXXX-XXXX-XXXX"))
  end

  def successful_purchase_without_code
    PurchaseSuccessMailerSerial.successful_purchase(demo_order, demo_discount, nil)
  end

  private

  def demo_order
    Order.joins(order_items: [:product, :variant]).last || Order.new(public_id: "DEMO-XXXX")
  end

  def demo_discount
    Discount.new(code: "DEMO20OFF", amount: 1, remaining: 1, percentage: 20,
                 game_name: "dokkan", expires_at: 3.months.from_now)
  end
end
