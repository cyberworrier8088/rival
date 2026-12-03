ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    # Add more helper methods to be used by all tests here...
  end
end

module SignInHelper
  # Signs in through the real login + callback, with Hack Club Auth's answer
  # replaced by `claims`.
  def sign_in_as(sub: "ident!fiona", given_name: "Fiona", **claims)
    original = HackClubAuth.method(:sign_in)
    HackClubAuth.define_singleton_method(:sign_in) { |_code| { "sub" => sub, "given_name" => given_name, **claims.stringify_keys } }

    ENV["HACKCLUB_CLIENT_ID"] ||= "test-client"
    get login_path
    state = Rack::Utils.parse_query(URI.parse(response.location).query)["state"]
    get auth_callback_path, params: { code: "c", state: state }
  ensure
    HackClubAuth.define_singleton_method(:sign_in, original)
  end
end

module GithubHelper
  # Answers GitHub API calls without the network: :public, :missing or
  # :down (GitHub can't be reached). Yields the requested URLs.
  def stub_github(answer = :public)
    requested = []
    original = GithubRepo.method(:api_get)
    GithubRepo.define_singleton_method(:api_get) do |url|
      requested << url
      case answer
      when :public then Net::HTTPOK.new("1.1", "200", "OK")
      when :missing then Net::HTTPNotFound.new("1.1", "404", "Not Found")
      when :down then raise GithubRepo::Unavailable, "test"
      end
    end
    yield requested
  ensure
    GithubRepo.define_singleton_method(:api_get, original)
  end
end

module HackatimeHelper
  # Starts linking Hackatime and comes back from it, with Hackatime's answer
  # replaced: an Identity, or an exception to raise. Returns the authorize URL.
  def link_hackatime(identity: Hackatime::Identity.new(uid: "42", trust_level: "green"), token: "hkt-token", project: nil)
    ENV["HACKATIME_CLIENT_ID"] ||= "hackatime-client"
    original = Hackatime.method(:link)
    Hackatime.define_singleton_method(:link) do |_code, code_verifier:|
      raise identity if identity.is_a?(Exception)
      [ token, identity ]
    end

    get new_hackatime_link_path(project:)
    authorize_url = response.location
    state = Rack::Utils.parse_query(URI.parse(authorize_url).query)["state"]
    get hackatime_callback_path, params: { code: "c", state: }
    authorize_url
  ensure
    Hackatime.define_singleton_method(:link, original)
  end
end

module HackatimeProjectsHelper
  # Marks the user as linked to Hackatime.
  def link_hackatime!(user, uid: "hk-#{user.id}")
    user.update!(hackatime_uid: uid, hackatime_access_token: "token-#{uid}")
  end

  # Answers Hackatime.projects without the network: a list of
  # [name, seconds], :expired or :down. Yields how many times it was asked.
  def stub_hackatime_projects(answer)
    calls = []
    original = Hackatime.method(:projects)
    Hackatime.define_singleton_method(:projects) do |user, refresh: false|
      calls << refresh
      case answer
      when :expired
        user.unlink_hackatime!
        raise Hackatime::Expired
      when :down then raise Hackatime::Error, "test"
      else answer.map { |name, seconds| Hackatime::TrackedProject.new(name:, seconds:) }
      end
    end
    yield calls
  ensure
    Hackatime.define_singleton_method(:projects, original)
  end
end

ActiveSupport::TestCase.include HackatimeProjectsHelper
ActionDispatch::IntegrationTest.include SignInHelper
ActionDispatch::IntegrationTest.include HackatimeHelper
ActiveSupport::TestCase.include GithubHelper
