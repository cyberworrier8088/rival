# Who is signed in, and a guard for pages that need someone to be.
module Authentication
  extend ActiveSupport::Concern

  included do
    helper_method :current_user, :signed_in?
  end

  private

  def current_user
    return @current_user if defined?(@current_user)
    @current_user = User.from_session(session[:user])
  end

  def signed_in? = current_user.present?

  def require_sign_in
    redirect_to login_path unless signed_in?
  end
end
