class Admin::ShipsController < Admin::BaseController
  def index
    @ships = paginate(Ship.includes(:user).order(created_at: :desc, id: :desc))
    @pending_count = Ship.pending.count
  end
end
