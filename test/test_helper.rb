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

ActionDispatch::IntegrationTest.include SignInHelper
ActiveSupport::TestCase.include GithubHelper
