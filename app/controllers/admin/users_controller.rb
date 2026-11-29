class Admin::UsersController < Admin::BaseController
  PER_PAGE = 50

  before_action :set_user, only: %i[ show promote ]

  def index
    @page = [ params[:page].to_i, 1 ].max
    # One extra row tells us whether there's a next page without a COUNT.
    users = User.order(:id).offset((@page - 1) * PER_PAGE).limit(PER_PAGE + 1).to_a
    @next_page = users.size > PER_PAGE
    @users = users.first(PER_PAGE)
  end

  def show
  end

  def promote
    if @user.admin?
      redirect_to admin_user_path(@user), notice: "#{@user.name} is already an admin."
    else
      @user.grant_role!(:admin)
      Rails.logger.info("[admin] user #{current_user.id} promoted user #{@user.id} to admin")
      redirect_to admin_user_path(@user), notice: "#{@user.name} is now an admin."
    end
  end

  private

  def set_user
    @user = User.find(params[:id])
  end
end
