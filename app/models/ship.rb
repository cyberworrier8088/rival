# A project as it was when it was shipped: what it said, where it lives and the
# Hackatime time behind it, kept even if the project changes or is deleted.
class Ship < ApplicationRecord
  STATUSES = %w[ pending ].freeze

  # Why a ready project still couldn't ship; the message is for the person.
  class NotShippable < StandardError; end

  belongs_to :user
  belongs_to :project, optional: true

  scope :pending, -> { where(status: "pending") }

  validates :name, :description, :repo_url, :demo_url, presence: true
  validates :status, inclusion: { in: STATUSES }

  def hackatime_hours = (hackatime_seconds / 3600.0).round(1)

  # Ships a project that's ready, with its time asked of Hackatime right now.
  # Raises NotShippable, or Hackatime::Error if Hackatime can't say.
  def self.ship!(project)
    tracked = Hackatime.projects(project.user, refresh: true).index_by(&:name)
    gone = project.hackatime_projects - tracked.keys
    if gone.any?
      raise NotShippable, "#{gone.to_sentence} isn't on Hackatime as a project started since " \
                          "#{Hackatime::START_DATE.to_fs(:long)} any more. Pick its projects again."
    end

    # Locked, so pressing Ship twice can't ship twice.
    project.with_lock do
      raise NotShippable, "#{project.name} is already in review." if project.pending_ships.exists?

      project.ships.create!(
        user: project.user,
        name: project.name, description: project.description,
        repo_url: project.repo_url, demo_url: project.demo_url,
        hackatime_projects: project.hackatime_projects,
        hackatime_seconds: project.hackatime_projects.sum { tracked.fetch(it).seconds })
    end
  end
end
