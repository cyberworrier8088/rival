class AddOnboardingFinishedAtToUsers < ActiveRecord::Migration[8.1]
  def change
    # Set once Mr. P's tour is done (or skipped); nil means it still shows.
    add_column :users, :onboarding_finished_at, :datetime
  end
end
