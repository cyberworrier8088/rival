# A person's projects. There's one page, /projects: each project opens in a
# popup there, and `?project=<id>` opens a given one (after saving, say).
class ProjectsController < DashboardController
  # Saving can ask GitHub about the repo; keep one person from burning
  # through the API limit.
  rate_limit to: 10, within: 1.minute, only: %i[ create update ship ],
             with: -> { redirect_to projects_path, alert: "That's a lot of saving at once. Wait a minute and try again." }

  # Only ever the signed-in person's own projects: anyone else's is a 404.
  before_action :set_project, only: %i[ update destroy ship ]

  def index
    @open_project_id = params[:project].to_i if params[:project].present?
    load_page
  end

  def create
    @new_project = current_user.projects.new(project_params)

    if @new_project.save
      # First project without Hackatime: link it straight away, so hours count
      # from the start. Hackatime sends them back to this project's popup.
      return redirect_to new_hackatime_link_path(project: @new_project.id) unless current_user.hackatime_linked?

      redirect_to projects_path(project: @new_project.id), notice: "#{@new_project.name} is ready. Good luck!"
    else
      render_page_with_errors
    end
  end

  def update
    if save_changes
      redirect_to projects_path(project: @form_project.id), notice: "Saved."
    else
      render_page_with_errors
    end
  end

  # Saves whatever is in the form, then ships it if every requirement is met.
  # Everything is checked again here, so the page can't be trusted to.
  def ship
    return render_page_with_errors unless save_changes

    back = projects_path(project: @form_project.id)
    return redirect_to back, alert: "Finish the requirements before shipping." unless @form_project.ready_to_ship?

    Ship.ship!(@form_project)
    redirect_to back, notice: "Shipped! #{@form_project.name} is in review."
  rescue Ship::NotShippable => e
    redirect_to back, alert: e.message
  rescue Hackatime::Expired
    redirect_to back, alert: "Hackatime stopped accepting your link, so nothing was shipped. Link it again, then ship."
  rescue Hackatime::Error => e
    Rails.logger.warn("[hackatime] #{e.message}")
    redirect_to back, alert: "Hackatime didn't answer, so nothing was shipped. Try again in a minute."
  end

  def destroy
    @project.destroy!
    redirect_to projects_path, notice: "#{@project.name} was deleted.", status: :see_other
  end

  private

  def set_project
    @project = current_user.projects.find(params[:id])
  end

  # Edits a separate copy, so if it fails the card and the popup's title keep
  # showing what's actually saved.
  def save_changes
    @form_project = current_user.projects.find(@project.id)
    @form_project.update(project_params)
  end

  def load_page
    @projects = current_user.projects.with_attached_cover_image.includes(:pending_ships).order(:created_at, :id)
    @new_project ||= current_user.projects.new
  end

  def render_page_with_errors
    load_page
    render :index, status: :unprocessable_content
  end

  def project_params
    params.expect(project: [ :name, :description, :demo_url, :repo_url, :cover_image, hackatime_projects: [] ])
  end
end
