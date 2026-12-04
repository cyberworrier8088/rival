require "test_helper"

class ShopControllerTest < ActionDispatch::IntegrationTest
  setup do
    @pi = ShopItem.create!(name: "Pi", description: "A computer.", price: 40, category: "hardware")
    @grant = ShopItem.create!(name: "Domain grant", description: "A domain.", price: 5, category: "grants")
    ShopItem.create!(name: "Secret", description: "Hidden.", price: 1, category: "swag", available: false)
    PawnTransaction.apply!(user: users(:fiona), amount: 10, reason: "test")
    sign_in_as sub: users(:fiona).hca_id
  end

  test "needs sign in" do
    delete logout_path
    get shop_path
    assert_redirected_to login_path
  end

  test "lists what's available, cheapest first, with how close you are" do
    get shop_path

    assert_select ".shop__lede .shop__balance .sr-only", text: "10 pawns"
    assert_select ".shop-item", count: 2
    assert_select ".shop-item:first-child .shop-item__name", text: "Domain grant"
    assert_select ".shop-item--affordable", count: 1 do
      assert_select "form[action='#{orders_path(shop_item_id: @grant.id)}'] button", text: /Order/
    end
    assert_select ".shop-item:not(.shop-item--affordable)" do
      assert_select "progress[max=40][value=10]"
      assert_select ".shop-item__short", text: "30 more pawns to go"
    end
    assert_select ".shop-item", text: /Secret/, count: 0
    assert_select ".shop-filter", count: 3 # everything, hardware, grants (no hidden swag)
  end

  test "filters by type, and ignores types that don't exist" do
    get shop_path(type: "hardware")
    assert_select ".shop-item", count: 1
    assert_select ".shop-filter[aria-current=page]", text: /Hardware/

    get shop_path(type: "'; DROP TABLE")
    assert_select ".shop-item", count: 2
  end

  test "an empty shop says so" do
    ShopItem.delete_all
    get shop_path
    assert_select ".shop-empty", text: /still being stocked/
  end

  test "the side nav shows your pawns on every page" do
    get projects_path
    assert_select ".side-nav__pawns", text: /10 pawns/
    assert_select ".side-nav__pawns img.pawn-icon[src*='bP']"
  end
end
