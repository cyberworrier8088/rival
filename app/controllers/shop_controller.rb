# What pawns can be spent on. `?type=hardware` shows one category.
class ShopController < DashboardController
  def index
    available = ShopItem.available
    @counts = available.group(:category).count
    @category = params[:type].presence_in(ShopItem::CATEGORIES)
    @items = available.cheapest_first.with_attached_image
    @items = @items.where(category: @category) if @category
  end
end
