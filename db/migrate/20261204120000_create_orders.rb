class CreateOrders < ActiveRecord::Migration[8.1]
  def change
    # An order takes its price out of the buyer's pawns straight away; a
    # rejection or cancellation gives them back (Order#reject!, #cancel!).
    # The name and price are copied so an order still reads right after the
    # item is edited or deleted.
    create_table :orders do |t|
      t.references :user, null: false, foreign_key: true
      t.references :shop_item, foreign_key: { on_delete: :nullify }
      t.references :reviewer, foreign_key: { to_table: :users, on_delete: :nullify }
      t.string :item_name, null: false
      t.integer :price, null: false
      t.string :status, null: false, default: "pending"
      t.string :note # why it was rejected, shown to the buyer
      t.datetime :reviewed_at
      t.timestamps
      t.check_constraint "price > 0", name: "orders_price_positive"
      t.check_constraint "status IN ('pending', 'approved', 'rejected', 'cancelled')", name: "orders_status_known"
      t.index %i[ user_id created_at ]
      t.index %i[ status created_at ]
    end
  end
end
