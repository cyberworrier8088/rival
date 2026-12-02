class ProjectsController < DashboardController
  # Each create asks GitHub about the repo; keep one person from burning
  # through the API limit.
  rate_limit to: 10, within: 1.minute, only: :create,
             with: -> { redirect_to projects_path, alert: "That's a lot of projects at once. Wait a minute and try again." }

  def index
    @projects = owned_projects
    @project = current_user.projects.new
  end

  def show
    @project = current_user.projects.with_attached_cover_image.find(params[:id])
  end

  def create
    @project = current_user.projects.new(project_params)

    if @project.save
      redirect_to @project, notice: "#{@project.name} is ready. Good luck!"
    else
      @projects = owned_projects
      render :index, status: :unprocessable_content
    end
  end

  private

  def owned_projects
    current_user.projects.with_attached_cover_image.order(:created_at, :id)
  end

  def project_params
    params.expect(project: %i[ name description demo_url repo_url cover_image ])
  end
end
