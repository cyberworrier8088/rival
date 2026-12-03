require "test_helper"

class Admin::ShipsControllerTest < ActionDispatch::IntegrationTest
  test "only admins see ships" do
    get admin_ships_path
    assert_redirected_to login_path

    sign_in_as sub: users(:fiona).hca_id
    get admin_ships_path
    assert_response :not_found
  end

  test "lists every ship, newest first, even when its project is gone" do
    project = projects(:knight_rider)
    old = Ship.create!(user: users(:fiona), project:, name: "Knight Rider", description: "d", repo_url: project.repo_url,
                       demo_url: "https://kr.example.com", hackatime_projects: [ "knight-rider" ], hackatime_seconds: 5_400,
                       created_at: 2.days.ago)
    gone = Ship.create!(user: users(:fiona), project: projects(:boss_bot), name: "Gone Bot", description: "d",
                        repo_url: "https://github.com/x/y", demo_url: "https://y.example.com")
    projects(:boss_bot).destroy!
    assert_nil gone.reload.project_id, "ships outlive their project"

    sign_in_as sub: users(:boss).hca_id
    get admin_ships_path

    assert_response :success
    assert_select ".admin-muted", text: /2 ships waiting for review/
    assert_select "tbody tr", count: 2
    assert_select "tbody tr:first-child td", text: "Gone Bot"
    assert_select "tbody tr:last-child" do
      assert_select "a[href='#{admin_project_path(project)}']", text: "Knight Rider"
      assert_select "td", text: "knight-rider"
      assert_select "td", text: "1.5 h"
      assert_select "a[href='https://kr.example.com'][target=_blank][rel~=noopener]", text: /Demo/
    end
    assert old.persisted?

    get admin_root_path
    assert_select "a[href='#{admin_ships_path}']", text: /Ships/
  end
end
