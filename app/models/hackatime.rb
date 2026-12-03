require "net/http"

# Client for Hackatime's OAuth (https://hackatime.hackclub.com/docs/oauth/oauth-apps).
# Linking only for now: builds the authorize URL (with PKCE), swaps the code
# for a token and asks who it belongs to. Tokens are long-lived (no refresh).
module Hackatime
  SITE = "https://hackatime.hackclub.com".freeze
  AUTHORIZE_URL = "#{SITE}/oauth/authorize".freeze
  TOKEN_URL = "#{SITE}/oauth/token".freeze
  ME_URL = "#{SITE}/api/v1/authenticated/me".freeze
  DEFAULT_REDIRECT_URI = "http://localhost:3000/hackatime/callback".freeze
  # `read` is for listing projects and hours later.
  SCOPES = %w[ profile read ].freeze

  # Who a token belongs to, and Hackatime's trust level for them ("red",
  # "yellow", "blue", "green", or nil if it didn't say).
  Identity = Data.define(:uid, :trust_level)

  class Error < StandardError; end

  module_function

  def client_id = ENV.fetch("HACKATIME_CLIENT_ID")
  def client_secret = ENV.fetch("HACKATIME_CLIENT_SECRET")
  def redirect_uri = ENV.fetch("HACKATIME_REDIRECT_URI", DEFAULT_REDIRECT_URI)

  # A PKCE verifier (kept in the session) and the challenge sent with it.
  def pkce_pair
    verifier = SecureRandom.urlsafe_base64(48)
    [ verifier, Base64.urlsafe_encode64(Digest::SHA256.digest(verifier), padding: false) ]
  end

  def authorize_url(state:, code_challenge:)
    query = URI.encode_www_form(
      client_id: client_id,
      redirect_uri: redirect_uri,
      response_type: "code",
      scope: SCOPES.join(" "),
      state: state,
      code_challenge: code_challenge,
      code_challenge_method: "S256"
    )
    "#{AUTHORIZE_URL}?#{query}"
  end

  # Swaps the code for a token, then asks Hackatime who it belongs to.
  # Returns [token, Identity].
  def link(code, code_verifier:)
    token = exchange_code(code, code_verifier:)
    [ token, identity(token) ]
  end

  def exchange_code(code, code_verifier:)
    uri = URI(TOKEN_URL)
    request = Net::HTTP::Post.new(uri, "Accept" => "application/json")
    request.set_form_data(
      client_id: client_id,
      client_secret: client_secret,
      redirect_uri: redirect_uri,
      code: code,
      code_verifier: code_verifier,
      grant_type: "authorization_code")
    response = http(uri) { it.request(request) }
    raise Error, "Token exchange failed (HTTP #{response.code})" unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body)["access_token"].presence or raise Error, "No access_token in the token response"
  rescue JSON::ParserError
    raise Error, "Token endpoint returned invalid JSON"
  end

  def identity(token)
    uri = URI(ME_URL)
    response = http(uri) { it.get(uri.request_uri, "Authorization" => "Bearer #{token}", "Accept" => "application/json") }
    raise Error, "Couldn't read the Hackatime account (HTTP #{response.code})" unless response.is_a?(Net::HTTPSuccess)

    me = JSON.parse(response.body)
    raise Error, "Hackatime didn't say who the account is" if me["id"].blank?

    Identity.new(uid: me["id"].to_s, trust_level: me.dig("trust_factor", "trust_level").presence&.to_s)
  rescue JSON::ParserError
    raise Error, "Hackatime returned invalid JSON"
  end

  def http(uri, &)
    Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 5, read_timeout: 10, &)
  rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError, OpenSSL::SSL::SSLError => e
    raise Error, "Couldn't reach Hackatime: #{e.class}"
  end
end
