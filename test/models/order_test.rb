require "test_helper"

class OrderTest < ActiveSupport::TestCase
  setup do
    @fiona = users(:fiona)
    @boss = users(:boss)
    @item = ShopItem.create!(name: "Pi", description: "A computer.", price: 40, category: "hardware")
    PawnTransaction.apply!(user: @fiona, amount: 100, reason: "test")
  end

  test "placing an order takes the pawns and records why" do
    order = Order.place!(user: @fiona, item: @item)

    assert order.pending?
    assert_equal [ "Pi", 40 ], [ order.item_name, order.price ]
    assert_equal 60, @fiona.reload.pawns
    assert_equal [ -40, "Ordered Pi" ], @fiona.pawn_transactions.order(:id).last.values_at(:amount, :reason)
  end

  test "can't order what you can't afford, or what's hidden" do
    @item.update!(price: 101)
    error = assert_raises(ActiveRecord::RecordInvalid) { Order.place!(user: @fiona, item: @item) }
    assert_match(/You need 1 more pawns/, error.message)

    @item.update!(price: 40, available: false)
    assert_raises(ActiveRecord::RecordInvalid) { Order.place!(user: @fiona, item: @item) }

    assert_equal 100, @fiona.reload.pawns
    assert_equal 0, Order.count
  end

  test "limits how many are waiting at once" do
    cheap = ShopItem.create!(name: "Sticker", description: "A sticker.", price: 1, category: "swag")
    Order::MAX_PENDING.times { Order.place!(user: @fiona, item: cheap) }

    error = assert_raises(ActiveRecord::RecordInvalid) { Order.place!(user: @fiona, item: cheap) }
    assert_match(/waiting already/, error.message)
    assert_equal 100 - Order::MAX_PENDING, @fiona.reload.pawns
  end

  test "approving keeps the pawns spent" do
    order = Order.place!(user: @fiona, item: @item)
    order.approve!(@boss)

    assert order.reload.approved?
    assert_equal [ @boss, true ], [ order.reviewer, order.reviewed_at.present? ]
    assert_equal 60, @fiona.reload.pawns
  end

  test "rejecting and cancelling give the pawns back" do
    order = Order.place!(user: @fiona, item: @item)
    order.reject!(@boss, note: "  Out of   stock ")
    assert_equal [ "rejected", "Out of stock" ], [ order.reload.status, order.note ]
    assert_equal 100, @fiona.reload.pawns

    order = Order.place!(user: @fiona, item: @item)
    order.cancel!
    assert order.reload.cancelled?
    assert_nil order.reviewer
    assert_equal 100, @fiona.reload.pawns
  end

  test "a decided order can't be decided again, so no double refund" do
    order = Order.place!(user: @fiona, item: @item)
    order.cancel!

    stale = Order.find(order.id)
    assert_raises(Order::Closed) { stale.reject!(@boss) }
    assert_raises(Order::Closed) { stale.approve!(@boss) }
    assert_equal 100, @fiona.reload.pawns
  end

  test "a bad note rolls the whole rejection back" do
    order = Order.place!(user: @fiona, item: @item)
    assert_raises(ActiveRecord::RecordInvalid) { order.reject!(@boss, note: "x" * 201) }

    assert order.reload.pending?
    assert_equal 60, @fiona.reload.pawns
  end

  test "orders outlive their item" do
    order = Order.place!(user: @fiona, item: @item)
    @item.destroy!

    assert_nil order.reload.shop_item_id
    assert_equal "Pi", order.item_name
  end
end
