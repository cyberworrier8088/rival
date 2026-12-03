class Project < ApplicationRecord
  COVER_CONTENT_TYPES = %w[ image/png image/jpeg image/webp ].freeze
  COVER_MAX_SIZE = 10.megabytes
  NAME_MAX_LENGTH = 80
  DESCRIPTION_MAX_LENGTH = 2_000

  # One line of the "Ready to ship?" checklist.
  ShipRequirement = Data.define(:key, :label, :met, :todo)

  belongs_to :user

  has_one_attached :cover_image do |attachable|
    # Resized to fit, never cropped: screenshots come in every shape and
    # people need to see all of theirs.
    attachable.variant :card, resize_to_limit: [ 800, 450 ], format: :webp
    attachable.variant :hero, resize_to_limit: [ 1600, 1600 ], format: :webp
  end

  normalizes :name, with: ->(value) { value.squish }
  normalizes :description, with: ->(value) { value.strip }
  normalizes :repo_url, with: ->(value) { GithubRepo.parse(value)&.url || value.strip }
  normalizes :demo_url, with: ->(value) { normalize_web_url(value) }

  validates :name, presence: true, length: { maximum: NAME_MAX_LENGTH }
  validates :description, presence: true, length: { maximum: DESCRIPTION_MAX_LENGTH }
  validates :repo_url, presence: true
  validate :repo_url_is_a_public_github_repo, if: -> { repo_url.present? && will_save_change_to_repo_url? }
  validate :demo_url_is_a_web_address, if: -> { demo_url.present? }
  validate :cover_image_is_an_acceptable_image, if: -> { cover_image.attached? }

  def self.normalize_web_url(value)
    value = value.strip
    return nil if value.empty?
    value.match?(%r{\A[a-z][a-z0-9+.-]*://}i) ? value : "https://#{value}"
  end

  def repo = GithubRepo.parse(repo_url)

  # What a project needs before it can ship. The page and the server both use
  # this, so the Ship button can't be enabled by editing the HTML. `todo`
  # finishes the sentence "Before shipping, ...".
  def ship_requirements
    [
      ShipRequirement.new(:cover_image, "Cover image", cover_image.attached?, "add a cover image"),
      ShipRequirement.new(:demo_url, "Demo link", demo_url.present?, "add a demo link"),
      ShipRequirement.new(:hackatime, "Linked Hackatime", hackatime_linked?, "link Hackatime")
    ]
  end

  def ready_to_ship? = ship_requirements.all?(&:met)

  # For now the owner having linked Hackatime is enough; picking the
  # Hackatime projects that count comes with hours.
  delegate :hackatime_linked?, to: :user

  private

  def repo_url_is_a_public_github_repo
    repo = self.repo
    if repo.nil?
      errors.add(:repo_url, "must be a GitHub repository link, like https://github.com/you/your-bot")
    elsif !repo.exists?
      errors.add(:repo_url, "isn't a public repository on GitHub. Check the link, and that the repo is public.")
    end
  rescue GithubRepo::Unavailable => e
    Rails.logger.warn("[github] couldn't check #{repo_url}: #{e.message}")
    errors.add(:repo_url, "couldn't be checked because GitHub didn't answer. Try again in a moment.")
  end

  def demo_url_is_a_web_address
    uri = URI.parse(demo_url)
    valid = uri.is_a?(URI::HTTP) && uri.host.present? && uri.host.include?(".") && demo_url.length <= 2_000
    errors.add(:demo_url, "must be a web address, like https://your-bot.example.com") unless valid
  rescue URI::InvalidURIError
    errors.add(:demo_url, "must be a web address, like https://your-bot.example.com")
  end

  # The type comes from the file's own bytes, never its name or the type the
  # browser claimed, so renaming a file to .png doesn't get it through.
  def cover_image_is_an_acceptable_image
    if (sniffed = sniffed_cover_content_type)
      cover_image.blob.content_type = sniffed
    end

    unless cover_image.blob.content_type.in?(COVER_CONTENT_TYPES)
      errors.add(:cover_image, "must be a PNG, JPEG or WEBP image")
    end
    if cover_image.blob.byte_size > COVER_MAX_SIZE
      errors.add(:cover_image, "must be #{ActiveSupport::NumberHelper.number_to_human_size(COVER_MAX_SIZE)} or smaller")
    end
  end

  # For a newly uploaded file: its type judged by magic bytes alone.
  def sniffed_cover_content_type
    attachable = attachment_changes["cover_image"]&.attachable
    io = attachable.is_a?(Hash) ? attachable[:io] : attachable.try(:to_io)
    return unless io

    Marcel::MimeType.for(io).tap { io.rewind }
  end
end
