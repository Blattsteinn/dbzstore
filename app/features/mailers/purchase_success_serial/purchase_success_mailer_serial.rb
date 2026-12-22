class PurchaseSuccessMailerSerial < ApplicationMailer
  # serial is nil when the variant had no code left at payment time; the email
  # then says the code follows manually (the owner gets ToSelfMailer#missing_serial).
  def successful_purchase(order, discount, serial)
    @order = order
    @email = order.email
    @discount = discount
    @serial = serial
    mail(to: @email, subject: "Order #{@order.public_id} delivery")
  end
end
