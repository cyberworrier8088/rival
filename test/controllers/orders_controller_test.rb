require "test_helper"

class OrdersControllerTest < ActionDispatch::IntegrationTest
  setup do
    @item = ShopItem.create!(name: "Pi", description: "A computer.", price: 40, category: "hardware")
    @fiona = users(:fiona)
    PawnTransaction.apply!(user: @fiona, amount: 50, reason: "test")
    sign_in_as sub: @fiona.hca_id
  end

  test "ordering takes the pawns and shows up under your orders" do
    post orders_path, params: { shop_item_id: @item.id }
    assert_redirected_to shop_path(anchor: "orders")
    assert_equal 10, @fiona.reload.pawns

    get shop_path
    assert_select "#orders .shop-order--pending" do
      assert_select ".shop-order__name", text: "Pi"
      assert_select ".flag", text: "In review"
      assert_select "button", text: "Cancel"
    end
  end

  test "the shop offers an order button only when you can afford the item" do
    get shop_path
    assert_select ".shop-item__order", count: 1

    @fiona.update_columns(pawns: 5)
    get shop_path
    assert_select ".shop-item__order", count: 0
    assert_select "progress"
  end

  test "can't order with too few pawns or for hidden items" do
    @fiona.update_columns(pawns: 5)
    post orders_path, params: { shop_item_id: @item.id }
    assert_match(/You need 35 more pawns/, flash[:alert])

    @item.update!(available: false)
    post orders_path, params: { shop_item_id: @item.id }
    assert_match(/isn't in the shop/, flash[:alert])

    assert_equal 0, Order.count
    assert_equal 5, @fiona.reload.pawns
  end

  test "cancelling refunds you" do
    order = Order.place!(user: @fiona, item: @item)
    patch cancel_order_path(order)

    assert_redirected_to shop_path(anchor: "orders")
    assert order.reload.cancelled?
    assert_equal 50, @fiona.reload.pawns
  end

  test "can't cancel after a decision, or someone else's order" do
    order = Order.place!(user: @fiona, item: @item)
    order.approve!(users(:boss))
    patch cancel_order_path(order)
    assert_match(/already approved/, flash[:alert])
    assert_equal 10, @fiona.reload.pawns

    other = Order.place!(user: users(:boss).tap { |boss| PawnTransaction.apply!(user: boss, amount: 40, reason: "t") }, item: @item)
    patch cancel_order_path(other)
    assert_response :not_found
    assert other.reload.pending?
  end

  test "needs sign in" do
    delete logout_path
    post orders_path, params: { shop_item_id: @item.id }
    assert_redirected_to login_path
  end
end
