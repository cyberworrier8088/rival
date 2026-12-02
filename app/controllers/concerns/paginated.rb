# Simple offset pagination. Fetches one extra row to know whether there's a
# next page, so no COUNT query is needed.
module Paginated
  extend ActiveSupport::Concern

  PER_PAGE = 50

  private

  def paginate(scope, per_page: self.class::PER_PAGE)
    @page = [ params[:page].to_i, 1 ].max
    records = scope.offset((@page - 1) * per_page).limit(per_page + 1).to_a
    @next_page = records.size > per_page
    records.first(per_page)
  end
end
