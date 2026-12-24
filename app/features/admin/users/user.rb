class User < ApplicationRecord
  has_many :orders,     dependent: :nullify

  devise :two_factor_authenticatable,
         :rememberable, :validatable

  def start_two_factor(password)
    return false if otp_required_for_login? || !valid_password?(password)

    update!(otp_secret: User.generate_otp_secret, consumed_timestep: nil)
  end

  def enable_two_factor(code)
    return false if otp_required_for_login? || !validate_and_consume_otp!(code)

    update!(otp_required_for_login: true)
  end

  def disable_two_factor(code)
    return false unless otp_required_for_login? && validate_and_consume_otp!(code)

    update!(otp_required_for_login: false, otp_secret: nil, consumed_timestep: nil)
  end
end
