class AdminController < DashboardController
  before_action :require_admin

  def index
  end

  private

  # Hide the page entirely from everyone else.
  def require_admin
    raise ActionController::RoutingError, "Not Found" unless current_user.admin?
  end
end
