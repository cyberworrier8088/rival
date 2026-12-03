class AddHackatimeProjectsToProjects < ActiveRecord::Migration[8.1]
  def change
    # Names of the person's Hackatime projects whose time counts for this one.
    add_column :projects, :hackatime_projects, :string, array: true, default: [], null: false
  end
end
