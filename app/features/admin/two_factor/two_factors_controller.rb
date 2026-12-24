class TwoFactorsController < ApplicationController
  SETUP_WINDOW = 10.minutes

  before_action :authenticate_admin!

  def show
    no_store
    @setup = setup_open?
  end

  def create
    if current_user.start_two_factor(params[:password].to_s)
      session[:two_factor_setup_at] = Time.current.to_i
      redirect_to two_factor_path
    else
      redirect_to two_factor_path, alert: "Wrong password."
    end
  end

  def update
    if !setup_open?
      redirect_to two_factor_path, alert: "The setup expired. Start again."
    elsif current_user.enable_two_factor(params[:code].to_s)
      session.delete(:two_factor_setup_at)
      redirect_to two_factor_path, notice: "Two-factor login is on."
    else
      redirect_to two_factor_path, alert: "That code is not valid. Try the next one."
    end
  end

  def destroy
    if current_user.disable_two_factor(params[:code].to_s)
      redirect_to two_factor_path, notice: "Two-factor login is off."
    else
      redirect_to two_factor_path, alert: "That code is not valid. Try the next one."
    end
  end

  private

  def setup_open?
    !current_user.otp_required_for_login? && current_user.otp_secret.present? &&
      session[:two_factor_setup_at].to_i > SETUP_WINDOW.ago.to_i
  end
end
