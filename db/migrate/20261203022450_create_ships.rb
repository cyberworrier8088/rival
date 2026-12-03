class CreateShips < ActiveRecord::Migration[8.1]
  def change
    # A project as it was when it was shipped, kept even if the project is
    # changed or deleted afterwards.
    create_table :ships do |t|
      t.references :user, null: false, foreign_key: true
      t.references :project, foreign_key: { on_delete: :nullify }
      t.string :name, null: false
      t.text :description, null: false
      t.string :repo_url, null: false
      t.string :demo_url, null: false
      t.string :hackatime_projects, array: true, default: [], null: false
      t.integer :hackatime_seconds, default: 0, null: false
      t.string :status, default: "pending", null: false
      t.timestamps
      t.index :status
    end
  end
end
