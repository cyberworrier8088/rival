class PagesController < ApplicationController
  SHOP_PREVIEW_LIMIT = 40

  def home
    @shop_items = ShopItem.available.cheapest_first.with_attached_image.limit(SHOP_PREVIEW_LIMIT).to_a
  end
end
