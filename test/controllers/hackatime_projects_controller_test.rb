require "test_helper"

class HackatimeProjectsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as sub: users(:fiona).hca_id
    link_hackatime!(users(:fiona))
    @project = projects(:knight_rider)
  end

  test "needs sign in" do
    delete logout_path
    get hackatime_projects_path(project: @project.id)
    assert_redirected_to login_path
  end

  test "lists projects to tick, with picks ticked and other projects' picks off limits" do
    @project.update_columns(hackatime_projects: [ "knight-rider", "retired" ])
    other = users(:fiona).projects.new(name: "Other", description: "x", repo_url: "https://github.com/fiona/o", hackatime_projects: [ "snake" ])
    other.save!(validate: false)

    stub_hackatime_projects([ [ "knight-rider", 7_380 ], [ "snake", 120 ], [ "fresh", 600 ] ]) do
      get hackatime_projects_path(project: @project.id)
    end

    assert_response :success
    assert_select "turbo-frame#project_#{@project.id}_hackatime" do
      assert_select "input[type=hidden][name='project[hackatime_projects][]'][value='']"
      assert_select ".ht-picker__chosen", text: "knight-rider, retired"
      assert_select "label", text: /knight-rider\s+2\.1 h/ do
        assert_select "input[checked][value=knight-rider]"
      end
      assert_select "label.ht-picker__option--taken", text: /snake\s+on Other/ do
        assert_select "input[disabled]"
      end
      assert_select "label", text: /fresh\s+10 min/ do
        assert_select "input:not([checked])"
      end
      assert_select "label.ht-picker__option--gone", text: /retired\s+not listed now/
    end
    assert_no_match(/<html/, response.body, "no layout")
  end

  test "selected[] shows what was ticked in a form re-shown with errors" do
    stub_hackatime_projects([ [ "a", 60 ], [ "b", 60 ] ]) do
      get hackatime_projects_path(project: @project.id, selected: [ "b" ])
    end
    assert_select "input[checked]", count: 1
    assert_select "input[checked][value=b]"
  end

  test "works for the new-project form too" do
    stub_hackatime_projects([ [ "a", 60 ] ]) { get hackatime_projects_path }
    assert_select "turbo-frame#new_project_hackatime input[value=a]"
  end

  test "says so when Hackatime is down, and offers linking again when the link was revoked" do
    stub_hackatime_projects(:down) { get hackatime_projects_path(project: @project.id) }
    assert_select ".hackatime-slot", text: /isn't answering/
    assert_select "a", text: "Try again"

    stub_hackatime_projects(:expired) { get hackatime_projects_path(project: @project.id) }
    assert_select "a[href='#{new_hackatime_link_path(project: @project.id)}'][data-turbo=false]", text: "Link"
  end

  test "only for your own projects" do
    get hackatime_projects_path(project: projects(:boss_bot).id)
    assert_response :not_found
  end
end
