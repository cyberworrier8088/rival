require "test_helper"

class HackatimeLinksControllerTest < ActionDispatch::IntegrationTest
  setup { ENV["HACKATIME_CLIENT_ID"] ||= "hackatime-client" }

  test "linking needs sign in" do
    get new_hackatime_link_path
    assert_redirected_to login_path
    get hackatime_callback_path, params: { code: "c", state: "s" }
    assert_redirected_to login_path
  end

  test "starting sends you to Hackatime with state and PKCE" do
    sign_in_as sub: users(:fiona).hca_id

    get new_hackatime_link_path

    url = URI.parse(response.location)
    query = Rack::Utils.parse_query(url.query)
    assert_equal "https://hackatime.hackclub.com/oauth/authorize", "#{url.scheme}://#{url.host}#{url.path}"
    assert_equal [ ENV["HACKATIME_CLIENT_ID"], "code", "profile read", "S256" ],
                 query.values_at("client_id", "response_type", "scope", "code_challenge_method")
    assert_equal Hackatime::DEFAULT_REDIRECT_URI, query["redirect_uri"]
    assert_match(/\A[0-9a-f]{48}\z/, query["state"])
    assert_match(/\A[\w-]{43}\z/, query["code_challenge"])
  end

  test "coming back links the account and returns to the project" do
    sign_in_as sub: users(:fiona).hca_id
    project = projects(:knight_rider)

    link_hackatime(project: project.id)

    assert_redirected_to projects_path(project: project.id)
    user = users(:fiona).reload
    assert user.hackatime_linked?
    assert_equal [ "42", "hkt-token", "green" ], user.values_at(:hackatime_uid, :hackatime_access_token, :hackatime_trust_level)
    assert_not_equal "hkt-token", user.read_attribute_before_type_cast(:hackatime_access_token), "token is encrypted at rest"
    assert project.reload.hackatime_linked?

    follow_redirect!
    assert_select "dialog [role=status]", text: /Hackatime is linked/
    assert_select "turbo-frame#project_#{project.id}_hackatime"
  end

  test "someone else's project isn't a place to come back to" do
    sign_in_as sub: users(:fiona).hca_id
    link_hackatime(project: projects(:boss_bot).id)
    assert_redirected_to projects_path
  end

  test "a callback that wasn't started here links nothing" do
    sign_in_as sub: users(:fiona).hca_id

    get hackatime_callback_path, params: { code: "c", state: "forged" }

    assert_redirected_to projects_path
    assert_equal "That Hackatime link expired or wasn't started here. Try again.", flash[:alert]
    assert_not users(:fiona).reload.hackatime_linked?
  end

  test "saying no on Hackatime comes back with a note" do
    sign_in_as sub: users(:fiona).hca_id
    get new_hackatime_link_path
    state = Rack::Utils.parse_query(URI.parse(response.location).query)["state"]

    get hackatime_callback_path, params: { error: "access_denied", state: }

    assert_match(/Hackatime wasn't linked \(access_denied\)/, flash[:alert])
    assert_not users(:fiona).reload.hackatime_linked?
  end

  test "one Hackatime account can't be linked to two people" do
    users(:boss).update!(hackatime_uid: "42", hackatime_access_token: "other")
    sign_in_as sub: users(:fiona).hca_id

    link_hackatime

    assert_equal "That Hackatime account is already linked to someone else here.", flash[:alert]
    assert_not users(:fiona).reload.hackatime_linked?
  end

  test "Hackatime failing comes back with a note" do
    sign_in_as sub: users(:fiona).hca_id

    link_hackatime(identity: Hackatime::Error.new("down"))

    assert_equal "We couldn't link Hackatime. Try again in a minute.", flash[:alert]
    assert_not users(:fiona).reload.hackatime_linked?
  end
end
