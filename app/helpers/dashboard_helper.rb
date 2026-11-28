module DashboardHelper
  SideNavItem = Data.define(:label, :path, :icon, :admin_only)

  # Side navigation in the signed-in area. `icon` is in app/assets/images.
  def side_nav_items
    [
      SideNavItem.new(label: "Projects", path: projects_path, icon: "side-nav/projects-logo.svg", admin_only: false),
      SideNavItem.new(label: "Shop", path: shop_path, icon: "side-nav/shop-logo.svg", admin_only: false),
      SideNavItem.new(label: "Admin", path: admin_path, icon: "side-nav/admin-logo.svg", admin_only: true)
    ].reject { |item| item.admin_only && !current_user&.admin? }
  end
end
