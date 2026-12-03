require "test_helper"

class OnboardingsControllerTest < ActionDispatch::IntegrationTest
  test "new people get Mr. P's tour on every signed-in page" do
    sign_in_as sub: users(:fiona).hca_id

    [ projects_path, shop_path ].each do |path|
      get path
      assert_select ".guide[data-controller=onboarding][hidden]" do
        assert_select "[data-onboarding-user-value='#{users(:fiona).id}'][data-onboarding-url-value='#{onboarding_path}']"
        assert_select "template[data-line=hello]", text: /Hey Fiona! I'm\s+Mr. P/
        assert_select "template[data-line=bots][data-choices='At least one|Nope, never|All the time']"
        assert_select "template[data-line=bots-1] a[href='https://en.wikipedia.org/wiki/Minimax'][rel~=noopener]"
        assert_select "img.guide__mr-p[src*='mr-p']"
      end
    end
    assert_select ".guide[data-onboarding-page-value=shop][data-onboarding-has-projects-value=true]"
  end

  test "the things Mr. P points at are marked" do
    sign_in_as sub: users(:fiona).hca_id
    get projects_path

    assert_select '.project-grid [data-onboarding="new-project"]'
    assert_select '.side-nav [data-onboarding="shop"]'
    assert_select '.side-nav [data-onboarding="projects"]'
    assert_select "dialog[aria-labelledby=new_project_title]" do
      %w[ cover hackatime create ].each { assert_select "[data-onboarding=#{it}]" }
    end
  end

  test "Mr. P says what happens with Hackatime depending on whether it's linked" do
    sign_in_as sub: users(:fiona).hca_id
    get projects_path
    assert_select "template[data-line=form-hackatime]", text: /I'll send you over to link it/

    link_hackatime!(users(:fiona))
    get projects_path
    assert_select "template[data-line=form-hackatime]", text: /Tick the ones you build this bot in/
  end

  test "finishing or skipping marks it done once, and it never shows again" do
    sign_in_as sub: users(:fiona).hca_id

    freeze_time do
      patch onboarding_path
      assert_response :no_content
      assert_equal Time.current, users(:fiona).reload.onboarding_finished_at
    end

    travel 1.day do
      patch onboarding_path
      assert_not_equal Time.current, users(:fiona).reload.onboarding_finished_at, "only set the first time"
    end

    get projects_path
    assert_select ".guide", count: 0
  end

  test "needs sign in" do
    patch onboarding_path
    assert_redirected_to login_path
  end
end
