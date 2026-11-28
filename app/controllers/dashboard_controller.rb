# Base for the signed-in area: side nav layout, sign-in required, and never
# cached since every page shows personal data.
class DashboardController < ApplicationController
  layout "dashboard"

  before_action :require_sign_in
  before_action { response.headers["Cache-Control"] = "no-store" }
end
