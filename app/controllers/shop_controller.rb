# What pawns can be spent on. `?type=hardware` shows one category.
class ShopController < DashboardController
  ORDERS_SHOWN = 10

  def index
    available = ShopItem.available
    @counts = available.group(:category).count
    @category = params[:type].presence_in(ShopItem::CATEGORIES)
    @items = available.cheapest_first.with_attached_image
    @items = @items.where(category: @category) if @category

    # Your latest orders; one extra row tells us whether there are more.
    orders = current_user.orders.newest_first.limit(ORDERS_SHOWN + 1).to_a
    @orders_more = orders.size > ORDERS_SHOWN
    @orders = orders.first(ORDERS_SHOWN)
    @pending_count = current_user.orders.pending.count
  end
end
