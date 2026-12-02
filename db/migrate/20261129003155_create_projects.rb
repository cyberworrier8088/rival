class CreateProjects < ActiveRecord::Migration[8.1]
  def change
    create_table :projects do |t|
      t.references :user, null: false, foreign_key: true
      t.string :name, null: false
      t.text :description, null: false
      t.string :demo_url
      t.string :repo_url, null: false

      t.timestamps
    end

    add_index :projects, [ :user_id, :created_at ]
  end
end
