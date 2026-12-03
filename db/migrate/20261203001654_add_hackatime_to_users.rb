class AddHackatimeToUsers < ActiveRecord::Migration[8.1]
  def change
    change_table :users, bulk: true do |t|
      t.string :hackatime_uid
      t.text :hackatime_access_token # encrypted (User encrypts it)
      t.string :hackatime_trust_level
      t.datetime :hackatime_linked_at
      t.index :hackatime_uid, unique: true
    end
  end
end
