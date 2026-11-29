class CreateUsers < ActiveRecord::Migration[8.1]
  def change
    create_table :users do |t|
      # Hack Club Auth's stable public ID (the ID token's `sub`, "ident!...").
      t.string :hca_id, null: false, index: { unique: true }

      t.string :email
      t.boolean :email_verified, null: false, default: false
      t.string :first_name
      t.string :last_name
      t.string :nickname
      t.string :slack_id
      t.string :verification_status
      t.boolean :ysws_eligible, null: false, default: false

      t.string :granted_roles, array: true, null: false, default: []
      t.datetime :last_signed_in_at

      t.timestamps
    end

    add_index :users, :email
    add_index :users, :granted_roles, using: :gin
  end
end
