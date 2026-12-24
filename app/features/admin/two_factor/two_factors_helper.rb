module TwoFactorsHelper
  def two_factor_qr(user)
    uri = user.otp_provisioning_uri(user.email, issuer: "Account Rift")
    png = RQRCode::QRCode.new(uri).as_png(size: 480, border_modules: 4)
    image_tag png.to_data_url, alt: "QR code for the authenticator app", width: 240, height: 240, class: "ar-qr"
  end
end
