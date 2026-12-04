require "test_helper"

class Admin::OrdersControllerTest < ActionDispatch::IntegrationTest
  setup do
    item = ShopItem.create!(name: "Pi", description: "A computer.", price: 40, category: "hardware")
    @fiona = users(:fiona)
    PawnTransaction.apply!(user: @fiona, amount: 100, reason: "test")
    @order = Order.place!(user: @fiona, item:)
  end

  test "lists pending orders first, and filters by status" do
    sign_in_as sub: users(:boss).hca_id
    Order.place!(user: @fiona, item: ShopItem.first).cancel!

    get admin_orders_path
    assert_select "tbody tr", count: 1
    assert_select "tbody .flag--pending", text: "In review"
    assert_select ".shop-filter[aria-current=page]", text: /Pending/

    get admin_orders_path(status: "cancelled")
    assert_select "tbody .flag--cancelled"

    get admin_orders_path(status: "all")
    assert_select "tbody tr", count: 2

    get admin_orders_path(status: "bogus") # falls back to pending
    assert_select "tbody tr", count: 1
  end

  test "approving" do
    sign_in_as sub: users(:boss).hca_id
    patch approve_admin_order_path(@order)

    assert_redirected_to admin_orders_path
    assert @order.reload.approved?
    assert_equal users(:boss), @order.reviewer
    assert_equal 60, @fiona.reload.pawns
  end

  test "rejecting refunds and tells the buyer why" do
    sign_in_as sub: users(:boss).hca_id
    patch reject_admin_order_path(@order), params: { note: "Out of stock" }

    assert @order.reload.rejected?
    assert_equal 100, @fiona.reload.pawns
    assert_equal users(:boss).id, @fiona.pawn_transactions.order(:id).last.admin_id

    delete logout_path
    sign_in_as sub: @fiona.hca_id
    get shop_path
    assert_select ".shop-order--rejected .shop-order__note", text: /Out of stock/
  end

  test "deciding twice does nothing the second time" do
    sign_in_as sub: users(:boss).hca_id
    patch reject_admin_order_path(@order)
    patch reject_admin_order_path(@order)

    assert_match(/already rejected/, flash[:alert])
    assert_equal 100, @fiona.reload.pawns
    assert_equal 1, @fiona.pawn_transactions.where("amount > 0 AND reason LIKE 'Refund%'").count
  end

  test "only admins" do
    sign_in_as sub: @fiona.hca_id
    get admin_orders_path
    assert_response :not_found
    patch approve_admin_order_path(@order)
    assert_response :not_found
    assert @order.reload.pending?
  end
end
