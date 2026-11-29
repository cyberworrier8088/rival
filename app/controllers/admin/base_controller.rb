# Every admin page: signed in (DashboardController) and an admin.
class Admin::BaseController < DashboardController
  before_action :require_admin
end
