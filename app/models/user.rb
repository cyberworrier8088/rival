# The signed-in person, built from the Hack Club Auth ID token claims kept in
# the (encrypted) session cookie. Not a database record.
class User < Data.define(:claims)
  # Claims worth keeping; see the OIDC guide in github.com/hackclub/auth.
  CLAIMS = %w[
    sub name given_name family_name nickname email email_verified
    verification_status ysws_eligible slack_id updated_at
  ].freeze

  def self.from_session(hash)
    new(claims: hash.freeze) if hash.is_a?(Hash) && hash["sub"].present?
  end

  def id = claims["sub"]
  def name = claims["name"].presence || claims["given_name"].presence || claims["email"]
  def first_name = claims["given_name"].presence || name

  # Admins are listed by Hack Club ID (the `sub` claim, e.g. "ident!abc123")
  # in ADMIN_IDS, comma separated.
  def admin?
    ENV.fetch("ADMIN_IDS", "").split(",").map(&:strip).include?(id)
  end
end
