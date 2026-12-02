require "test_helper"

class ProjectsControllerTest < ActionDispatch::IntegrationTest
  def valid_params(**overrides)
    { project: { name: "Snake Charmer", description: "Plays snake.", repo_url: "https://github.com/fiona/snake",
                 demo_url: "", **overrides } }
  end

  test "projects pages need sign in" do
    get projects_path
    assert_redirected_to login_path
    get project_path(projects(:knight_rider))
    assert_redirected_to login_path
    post projects_path, params: valid_params
    assert_redirected_to login_path
  end

  test "index shows the count, the user's own cards and a plus card" do
    sign_in_as sub: users(:fiona).hca_id
    get projects_path

    assert_response :success
    assert_select ".projects__lede", text: /You have 1 project\.\s+Want to start a new one\?/
    assert_select ".project-grid > li", count: 2
    assert_select "a.project-card[href='#{project_path(projects(:knight_rider))}']", text: /Knight Rider/
    assert_select ".project-card", text: /Boss Bot/, count: 0
    assert_select ".project-grid > li:last-child button.project-card--new[data-action='dialog#open']"
    assert_select "dialog.modal form[action='#{projects_path}'][enctype='multipart/form-data']" do
      assert_select "input[type=file][name='project[cover_image]'][accept='image/png,image/jpeg,image/webp']"
      assert_select "input[name='project[name]'][required]"
      assert_select "textarea[name='project[description]'][required]"
      assert_select "input[name='project[demo_url]']:not([required])"
      assert_select "input[name='project[repo_url]'][required]"
    end
    assert_select "[data-dialog-open-value=false]"
  end

  test "creating a project saves it for the user and shows it" do
    sign_in_as sub: users(:fiona).hca_id

    stub_github(:public) do
      assert_difference -> { users(:fiona).projects.count } do
        post projects_path, params: valid_params(
          repo_url: "github.com/fiona/snake.git", demo_url: "https://snake.example.com",
          cover_image: fixture_file_upload("cover.png", "image/png"))
      end
    end

    project = users(:fiona).projects.order(:id).last
    assert_redirected_to project_path(project)
    assert project.cover_image.attached?
    assert_equal "https://github.com/fiona/snake", project.repo_url

    follow_redirect!
    assert_select "[role=status]", text: /Snake Charmer is ready/
    assert_select "h1", text: "Snake Charmer."
    assert_select "img.project-hero__cover"
    assert_select "a[href='https://snake.example.com'][target=_blank][rel~=noopener]", text: /Try the demo/
    assert_select "a[href='https://github.com/fiona/snake'][rel~=noopener]", text: /fiona\/snake/
  end

  test "invalid projects re-open the dialog with errors" do
    sign_in_as sub: users(:fiona).hca_id

    stub_github(:missing) do
      assert_no_difference -> { Project.count } do
        post projects_path, params: valid_params(name: "")
      end
    end

    assert_response :unprocessable_content
    assert_select "[data-dialog-open-value=true]"
    assert_select "[role=alert]", text: /Fix the fields marked below/
    assert_select "#project_name[aria-invalid=true][aria-describedby=project_name_error]"
    assert_select "#project_name_error", text: "Name can't be blank"
    assert_select "#project_repo_url_error", text: /\AGitHub repo isn.t a public repository/
    assert_select "#project_repo_url[value='https://github.com/fiona/snake']"
  end

  test "people can't create projects for someone else" do
    sign_in_as sub: users(:fiona).hca_id

    stub_github(:public) { post projects_path, params: valid_params.deep_merge(project: { user_id: users(:boss).id }) }

    assert_equal users(:fiona), Project.order(:id).last.user
  end

  test "people can only see their own projects" do
    sign_in_as sub: users(:fiona).hca_id

    get project_path(projects(:knight_rider))
    assert_response :success
    assert_select "h1", text: "Knight Rider."
    assert_select ".project-hero__nudge", text: /No cover image yet/

    get project_path(projects(:boss_bot))
    assert_response :not_found
  end

  # Edit -------------------------------------------------------------------

  test "the project page has edit and delete, with the form filled in" do
    sign_in_as sub: users(:fiona).hca_id
    project = projects(:knight_rider)

    get project_path(project)
    assert_select "[data-dialog-open-value=false] button", text: /Edit/
    assert_select "form[action='#{project_path(project)}'] input[name=_method][value=patch]", count: 1
    assert_select "#project-form-title", text: "Edit project."
    assert_select "#project_name[value='Knight Rider']"
    assert_select "#project_repo_url[value='https://github.com/fiona/knight-rider']"
    assert_select "button", text: /Save changes/
    assert_select "dialog form[action='#{project_path(project)}'] input[name=_method][value=delete]", count: 1
    assert_select "dialog button[autofocus]", text: "Keep it"
  end

  test "owners can edit their project without GitHub being asked again" do
    sign_in_as sub: users(:fiona).hca_id
    project = projects(:knight_rider)

    stub_github(:missing) do |requested|
      patch project_path(project), params: { project: { name: "Knight Rider II", description: "Now with bishops." } }
      assert_empty requested
    end

    assert_redirected_to project_path(project)
    assert_equal [ "Knight Rider II", "Now with bishops." ], project.reload.values_at(:name, :description)
    follow_redirect!
    assert_select "[role=status]", text: "Saved."
  end

  test "changing the repo checks it again" do
    sign_in_as sub: users(:fiona).hca_id
    project = projects(:knight_rider)

    stub_github(:missing) { patch project_path(project), params: { project: { repo_url: "github.com/fiona/gone" } } }

    assert_response :unprocessable_content
    assert_equal "https://github.com/fiona/knight-rider", project.reload.repo_url
    assert_select "[data-dialog-open-value=true]"
    assert_select "#project_repo_url_error", text: /isn.t a public repository/
  end

  test "a failed edit keeps showing the saved project behind the form" do
    sign_in_as sub: users(:fiona).hca_id
    project = projects(:knight_rider)

    patch project_path(project), params: { project: { name: "" } }

    assert_response :unprocessable_content
    assert_select "h1", text: "Knight Rider."
    assert_select "#project_name[aria-invalid=true]"
    assert_select "#project_name_error", text: "Name can't be blank"
    assert_equal "Knight Rider", project.reload.name
  end

  test "adding or replacing the cover image" do
    sign_in_as sub: users(:fiona).hca_id
    project = projects(:knight_rider)

    patch project_path(project), params: { project: { cover_image: fixture_file_upload("cover.png", "image/png") } }
    assert project.reload.cover_image.attached?
    first_blob = project.cover_image.blob

    get project_path(project)
    assert_select "img.cover-drop__preview[alt='Current cover'][src]:not([hidden])"

    patch project_path(project), params: { project: { cover_image: fixture_file_upload("cover.webp", "image/webp") } }
    assert_equal "image/webp", project.reload.cover_image.blob.content_type
    assert_not_equal first_blob, project.cover_image.blob
  end

  test "a bad cover image is rejected and the old one kept" do
    sign_in_as sub: users(:fiona).hca_id
    project = projects(:knight_rider)
    project.cover_image.attach(fixture_file_upload("cover.png", "image/png"))
    blob = project.cover_image.blob

    patch project_path(project), params: { project: { cover_image: fixture_file_upload("not-an-image.png", "image/png") } }

    assert_response :unprocessable_content
    assert_equal blob, project.reload.cover_image.blob
    assert_select "#project-cover-error", text: /must be a PNG, JPEG or WEBP/
  end

  test "editing can't move a project to someone else" do
    sign_in_as sub: users(:fiona).hca_id
    project = projects(:knight_rider)

    patch project_path(project), params: { project: { name: "Mine", user_id: users(:boss).id } }

    assert_equal users(:fiona), project.reload.user
  end

  # Delete -----------------------------------------------------------------

  test "owners can delete their project" do
    sign_in_as sub: users(:fiona).hca_id
    project = projects(:knight_rider)

    assert_difference -> { Project.count }, -1 do
      delete project_path(project)
    end
    assert_redirected_to projects_path
    assert_response :see_other
    follow_redirect!
    assert_select "[role=status]", text: "Knight Rider was deleted."
    assert_select ".projects__lede", text: /You have 0 projects/
  end

  test "deleting a project removes its cover image too" do
    sign_in_as sub: users(:fiona).hca_id
    project = projects(:knight_rider)
    project.cover_image.attach(fixture_file_upload("cover.png", "image/png"))

    assert_enqueued_with(job: ActiveStorage::PurgeJob) { delete project_path(project) }
  end

  test "nobody can edit or delete someone else's project" do
    sign_in_as sub: users(:fiona).hca_id
    project = projects(:boss_bot)

    patch project_path(project), params: { project: { name: "Pwned" } }
    assert_response :not_found
    delete project_path(project)
    assert_response :not_found

    assert_equal "Boss Bot", project.reload.name
  end

  test "editing and deleting need sign in" do
    patch project_path(projects(:knight_rider)), params: { project: { name: "x" } }
    assert_redirected_to login_path
    delete project_path(projects(:knight_rider))
    assert_redirected_to login_path
    assert Project.exists?(projects(:knight_rider).id)
  end
end
