require "test_helper"

class Admin::ShopItemsControllerTest < ActionDispatch::IntegrationTest
  def item_params(**overrides)
    { shop_item: { name: "Pi", description: "A computer.", price: "40", category: "hardware", available: "1", **overrides } }
  end

  test "only admins can manage the shop" do
    item = ShopItem.create!(name: "Pi", description: "x", price: 1, category: "hardware")
    sign_in_as sub: users(:fiona).hca_id

    get admin_shop_items_path
    assert_response :not_found
    post admin_shop_items_path, params: item_params
    assert_response :not_found
    patch admin_shop_item_path(item), params: item_params(price: "1000")
    assert_response :not_found
    delete admin_shop_item_path(item)
    assert_response :not_found

    assert_equal 1, item.reload.price
  end

  test "admins add an item with a picture" do
    sign_in_as sub: users(:boss).hca_id

    get new_admin_shop_item_path
    assert_select "form[action='#{admin_shop_items_path}'][enctype='multipart/form-data']" do
      assert_select "select[name='shop_item[category]'] option[value=grants]"
      assert_select "input[type=file][name='shop_item[image]']"
    end

    assert_difference -> { ShopItem.count } do
      post admin_shop_items_path, params: item_params(image: fixture_file_upload("cover.png", "image/png"))
    end
    assert_redirected_to admin_shop_items_path
    assert ShopItem.last.image.attached?

    follow_redirect!
    assert_select "[role=status]", text: "Pi is in the shop."
    assert_select ".admin-table td", text: "Hardware"
  end

  test "bad items come back with the errors" do
    sign_in_as sub: users(:boss).hca_id

    post admin_shop_items_path, params: item_params(price: "-3", category: "snacks")

    assert_response :unprocessable_content
    assert_select "#shop_item_price_error", text: /must be greater than 0/
    assert_select "#shop_item_category_error", text: /must be one of/
  end

  test "admins edit, hide and delete items" do
    item = ShopItem.create!(name: "Pi", description: "x", price: 1, category: "hardware")
    sign_in_as sub: users(:boss).hca_id

    get edit_admin_shop_item_path(item)
    assert_select "input[name='shop_item[name]'][value=Pi]"

    patch admin_shop_item_path(item), params: item_params(price: "55", available: "0")
    assert_equal [ 55, false ], item.reload.values_at(:price, :available)

    delete admin_shop_item_path(item)
    assert_redirected_to admin_shop_items_path
    assert_not ShopItem.exists?(item.id)
  end
end
