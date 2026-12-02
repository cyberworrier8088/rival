require "test_helper"

class Admin::ProjectsControllerTest < ActionDispatch::IntegrationTest
  test "admin project pages are hidden from non-admins" do
    sign_in_as sub: users(:fiona).hca_id

    get admin_projects_path
    assert_response :not_found
    get admin_project_path(projects(:knight_rider))
    assert_response :not_found
  end

  test "admins see every project, with owners" do
    sign_in_as sub: users(:boss).hca_id

    get admin_root_path
    assert_select "a.admin-link[href='#{admin_projects_path}']", text: /2 projects/

    get admin_projects_path
    assert_response :success
    assert_select ".admin-table tbody tr", count: 2
    assert_select "a[href='#{admin_project_path(projects(:knight_rider))}']", text: "Knight Rider"
    assert_select "a[href='#{admin_user_path(users(:fiona))}']", text: "Fiona Hackworth"
  end

  test "admin project page shows everything about the project" do
    sign_in_as sub: users(:boss).hca_id

    get admin_project_path(projects(:knight_rider))
    assert_response :success
    assert_select "h1", text: "Knight Rider."
    assert_select ".admin-details__row", text: /Owner\s*Fiona Hackworth/
    assert_select ".admin-details__row a[href='https://github.com/fiona/knight-rider'][rel~=noopener]"
    assert_select ".admin-details__row", text: /Demo link\s*https:\/\/knight-rider.example.com/
    assert_select "a.side-nav__link[aria-current=page]", text: /Admin/
  end

  test "admin user page lists the user's projects" do
    sign_in_as sub: users(:boss).hca_id

    get admin_user_path(users(:fiona))
    assert_select ".admin-table a[href='#{admin_project_path(projects(:knight_rider))}']", text: "Knight Rider"
    assert_select ".admin-table", text: /Boss Bot/, count: 0
  end
end
