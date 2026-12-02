require "net/http"

# A public GitHub repository, parsed from a URL people paste in.
#
# Safety: only URLs matching a strict github.com/<owner>/<repo> pattern are
# accepted, and the only request ever made is to api.github.com for that one
# owner/repo pair (never to the URL as given), with short timeouts and no
# redirects followed.
class GithubRepo
  # GitHub's own limits: owners are 1-39 alphanumerics or single hyphens,
  # repos are 1-100 of letters, digits, ".", "-" and "_".
  URL_PATTERN = %r{
    \A(?:https?://)?(?:www\.)?github\.com/
    (?<owner>[A-Za-z0-9](?:[A-Za-z0-9]|-(?=[A-Za-z0-9])){0,38})/
    (?<name>[A-Za-z0-9._-]{1,100}?)
    (?:\.git)?/?\z
  }xi
  API_URL = "https://api.github.com/repos/%s/%s".freeze

  # GitHub couldn't be asked (network trouble, rate limit, outage).
  class Unavailable < StandardError; end

  attr_reader :owner, :name

  def self.parse(url)
    match = URL_PATTERN.match(url.to_s.strip)
    return unless match
    return if match[:name].match?(/\A\.+\z/) # "." and ".." aren't repos.

    new(match[:owner], match[:name])
  end

  def initialize(owner, name)
    @owner = owner
    @name = name
  end

  def slug = "#{owner}/#{name}"
  def url = "https://github.com/#{slug}"

  # True if the repo exists and is public, false if GitHub says it doesn't.
  # Raises Unavailable when we can't tell.
  def exists?
    response = self.class.api_get(format(API_URL, owner, name))

    case response
    when Net::HTTPOK, Net::HTTPMovedPermanently then true # 301: renamed, still a repo.
    when Net::HTTPNotFound then false
    else raise Unavailable, "GitHub answered HTTP #{response.code}"
    end
  end

  def self.api_get(url)
    uri = URI(url)
    request = Net::HTTP::Get.new(uri,
      "Accept" => "application/vnd.github+json",
      "User-Agent" => "Rival",
      "X-GitHub-Api-Version" => "2022-11-28")
    # Optional: a token lifts the anonymous limit of 60 requests an hour.
    request["Authorization"] = "Bearer #{ENV["GITHUB_TOKEN"]}" if ENV["GITHUB_TOKEN"].present?

    Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 3, read_timeout: 5) { |http| http.request(request) }
  rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError, OpenSSL::SSL::SSLError => e
    raise Unavailable, e.class.name
  end
end
