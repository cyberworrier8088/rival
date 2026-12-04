# Orders to approve or reject. `?status=approved` filters; pending by default.
class Admin::OrdersController < Admin::BaseController
  before_action :set_order, only: %i[ approve reject ]

  def index
    @status = params[:status].presence_in(Order::STATUSES + %w[ all ]) || "pending"
    @counts = Order.group(:status).count
    scope = @status == "all" ? Order.all : Order.where(status: @status)
    # Oldest first while pending (first come, first served), newest first otherwise.
    scope = @status == "pending" ? scope.order(:created_at, :id) : scope.newest_first
    @orders = paginate(scope.includes(:user, :reviewer))
  end

  def approve
    @order.approve!(current_user)
    log("approved")
    redirect_back_or_to admin_orders_path, notice: "Approved #{@order.item_name} for #{@order.user.name}.", status: :see_other
  rescue Order::Closed => error
    redirect_back_or_to admin_orders_path, alert: error.message, status: :see_other
  end

  def reject
    @order.reject!(current_user, note: params[:note].to_s)
    log("rejected")
    redirect_back_or_to admin_orders_path, notice: "Rejected #{@order.item_name}. #{@order.user.name} got #{@order.price} pawns back.", status: :see_other
  rescue Order::Closed, ActiveRecord::RecordInvalid => error
    redirect_back_or_to admin_orders_path, alert: error.message, status: :see_other
  end

  private

  def set_order
    @order = Order.includes(:user).find(params[:id])
  end

  def log(action)
    Rails.logger.info("[admin] user #{current_user.id} #{action} order #{@order.id}")
  end
end
