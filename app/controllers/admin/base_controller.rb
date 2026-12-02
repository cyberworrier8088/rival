# Every admin page: signed in (DashboardController) and an admin.
class Admin::BaseController < DashboardController
  include Paginated

  before_action :require_admin
end
