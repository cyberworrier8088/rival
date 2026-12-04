class CreatePawnsAndShopItems < ActiveRecord::Migration[8.1]
  def change
    # The balance, kept on the user so the sidebar needs no query. Every
    # change to it is a pawn_transactions row, written in the same database
    # transaction (PawnTransaction.apply!).
    add_column :users, :pawns, :integer, default: 0, null: false
    add_check_constraint :users, "pawns >= 0", name: "users_pawns_not_negative"

    create_table :pawn_transactions do |t|
      t.references :user, null: false, foreign_key: true
      t.references :admin, foreign_key: { to_table: :users } # who made it, for adjustments
      t.integer :amount, null: false
      t.integer :balance_after, null: false
      t.string :reason, null: false
      t.datetime :created_at, null: false
      t.check_constraint "amount <> 0", name: "pawn_transactions_amount_not_zero"
      t.index %i[ user_id created_at ]
    end

    create_table :shop_items do |t|
      t.string :name, null: false
      t.text :description, null: false
      t.integer :price, null: false
      t.string :category, null: false
      t.boolean :available, default: true, null: false
      t.timestamps
      t.check_constraint "price > 0", name: "shop_items_price_positive"
      t.index %i[ available category price ]
    end
  end
end
