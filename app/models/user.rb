# Someone who has signed in with Hack Club Auth. Created on first sign in and
# refreshed from the ID token claims on every sign in after that.
class User < ApplicationRecord
  ROLES = %w[ admin ].freeze

  # ID token claim => column.
  CLAIM_ATTRIBUTES = {
    "email" => :email,
    "email_verified" => :email_verified,
    "given_name" => :first_name,
    "family_name" => :last_name,
    "nickname" => :nickname,
    "slack_id" => :slack_id,
    "verification_status" => :verification_status,
    "ysws_eligible" => :ysws_eligible
  }.freeze

  has_many :projects, dependent: :destroy
  has_many :ships, dependent: :destroy
  has_many :pawn_transactions, dependent: :destroy
  has_many :orders, dependent: :destroy

  # Linking Hackatime gives us their Hackatime ID and a token that can read
  # their projects and hours.
  encrypts :hackatime_access_token

  validates :hca_id, presence: true, uniqueness: true
  validate :granted_roles_are_known
  validates :hackatime_uid, uniqueness: { message: "is already linked to someone else here" }, allow_nil: true

  scope :admins, -> { where("granted_roles @> ARRAY[?]::varchar[]", "admin") }

  # Finds or creates the user for verified ID token claims and records the
  # sign in. Only claims that were sent overwrite stored values, so a
  # narrower scope later never blanks out what we already have.
  def self.sign_in_from_claims!(claims)
    attempts = 0
    begin
      user = find_or_initialize_by(hca_id: claims.fetch("sub"))
      user.assign_attributes(claims.slice(*CLAIM_ATTRIBUTES.keys).compact.transform_keys(CLAIM_ATTRIBUTES))
      user.granted_roles |= [ "admin" ] if bootstrap_admin?(user.hca_id)
      user.last_signed_in_at = Time.current
      user.save!
      user
    rescue ActiveRecord::RecordNotUnique
      # Two first sign ins raced on the unique index; the other one won.
      retry if (attempts += 1) == 1
      raise
    end
  end

  # ADMIN_IDS (comma-separated Hack Club IDs) promotes people on sign in, so
  # there's always a way to create the first admin.
  def self.bootstrap_admin?(hca_id)
    ENV.fetch("ADMIN_IDS", "").split(",").map(&:strip).include?(hca_id)
  end

  def name = [ first_name, last_name ].compact_blank.join(" ").presence || nickname.presence || email
  def greeting_name = first_name.presence || name

  def onboarding_finished? = onboarding_finished_at.present?

  def hackatime_linked? = hackatime_uid.present? && hackatime_access_token.present?

  # When Hackatime stops accepting their token (revoked there), so they can
  # link again. Their projects keep the Hackatime project names they picked.
  def unlink_hackatime!
    Hackatime.forget(self)
    update!(hackatime_uid: nil, hackatime_access_token: nil, hackatime_trust_level: nil, hackatime_linked_at: nil)
  end

  def role?(role) = granted_roles.include?(role.to_s)
  def admin? = role?(:admin)

  def grant_role!(role)
    update!(granted_roles: granted_roles | [ role.to_s ])
  end

  private

  def granted_roles_are_known
    unknown = granted_roles - ROLES
    errors.add(:granted_roles, "has unknown roles: #{unknown.join(", ")}") if unknown.any?
  end
end
