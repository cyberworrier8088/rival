require "test_helper"

class ShopItemTest < ActiveSupport::TestCase
  def item(**attributes)
    ShopItem.new(name: "Pi", description: "A computer.", price: 40, category: "hardware", **attributes)
  end

  test "valid with a name, description, whole-number price and known type" do
    assert item.valid?
    assert_not item(price: 0).valid?
    assert_not item(price: 2.5).valid?
    assert_not item(price: ShopItem::MAX_PRICE + 1).valid?
    assert_not item(category: "snacks").valid?
    assert_not item(name: " ").valid?
  end

  test "pictures are checked by their bytes, like project covers" do
    shop_item = item
    shop_item.image.attach(io: file_fixture("not-an-image.png").open, filename: "x.png", content_type: "image/png")
    assert_not shop_item.valid?
    assert_includes shop_item.errors[:image], "must be a PNG, JPEG or WEBP image"
  end
end
