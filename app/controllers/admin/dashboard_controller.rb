class Admin::DashboardController < Admin::BaseController
  def index
    @user_count = User.count
    @project_count = Project.count
    @pending_ship_count = Ship.pending.count
  end
end
