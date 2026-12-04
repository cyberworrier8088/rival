module OrdersHelper
  STATUS_LABELS = {
    "pending" => "In review",
    "approved" => "Approved",
    "rejected" => "Rejected",
    "cancelled" => "Cancelled"
  }.freeze

  def order_status_label(order) = STATUS_LABELS.fetch(order.status)

  # What's happening to an order, in words for the person who placed it.
  def order_stage_text(order)
    case order.status
    when "pending" then "Waiting for someone to look at it. You can cancel until then."
    when "approved" then "Approved on #{order.reviewed_at.to_date.to_fs(:long)}. Nice!"
    when "rejected" then "Not approved, so your #{pluralize(order.price, "pawn")} came back."
    else "Cancelled, and your #{pluralize(order.price, "pawn")} came back."
    end
  end
end
