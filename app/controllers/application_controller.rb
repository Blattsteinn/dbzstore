class ApplicationController < ActionController::Base
  include Pagy::Method
  
  # Shifting away from User Based as site will function as userless.
  # before_action :authenticate_user!

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  helper_method :admin_page?

  # Every action behind authenticate_admin! renders inside the admin shell
  # (sidebar + content, no storefront nav); everything else uses the storefront layout.
  layout -> { admin_page? ? "admin" : "application" }

  private
  def admin_page?
    @admin_page == true
  end

  def authenticate_admin!
    authenticate_user!
    if current_user.admin?
      @admin_page = true
    else
      redirect_to root_path, alert: "You must be an admin"
    end
  end

  def honeypot_check
    if params[:contact_me_by_fax_only].present?
      head :ok
      return
    end
  end

end
