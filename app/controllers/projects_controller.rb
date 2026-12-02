class ProjectsController < DashboardController
  # Saving can ask GitHub about the repo; keep one person from burning
  # through the API limit.
  rate_limit to: 10, within: 1.minute, only: %i[ create update ],
             with: -> { redirect_back_or_to projects_path, alert: "That's a lot of saving at once. Wait a minute and try again." }

  # Only ever the signed-in person's own projects: anyone else's is a 404.
  before_action :set_project, only: %i[ show update destroy ship ]

  def index
    @projects = owned_projects
    @project = current_user.projects.new
  end

  def show
    @form_project = @project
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

  def update
    # Edit a copy, so the page behind the form keeps showing what's saved.
    @form_project = current_user.projects.find(@project.id)

    if @form_project.update(project_params)
      redirect_to @form_project, notice: "Saved."
    else
      render :show, status: :unprocessable_content
    end
  end

  # Placeholder until shipping exists: re-checks the requirements on the
  # server, since the button in the page can't be trusted.
  def ship
    if @project.ready_to_ship?
      redirect_to @project, notice: "You're ready! Shipping opens soon, so nothing was sent yet."
    else
      redirect_to @project, alert: "Finish the checklist before shipping."
    end
  end

  def destroy
    @project.destroy!
    redirect_to projects_path, notice: "#{@project.name} was deleted.", status: :see_other
  end

  private

  def set_project
    @project = current_user.projects.with_attached_cover_image.find(params[:id])
  end

  def owned_projects
    current_user.projects.with_attached_cover_image.order(:created_at, :id)
  end

  def project_params
    params.expect(project: %i[ name description demo_url repo_url cover_image ])
  end
end
