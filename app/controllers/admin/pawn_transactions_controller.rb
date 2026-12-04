# Admins adding or taking away someone's pawns, with a reason that's kept.
class Admin::PawnTransactionsController < Admin::BaseController
  def create
    user = User.find(params[:user_id])
    fields = params.expect(pawn_transaction: %i[ amount reason ])
    # The amount is always typed as a count; the button pressed says which way.
    count = Integer(fields[:amount].to_s.strip, 10, exception: false)&.abs
    amount = params[:direction] == "subtract" ? count&.then { -it } : count

    transaction = PawnTransaction.apply!(user:, amount:, reason: fields[:reason], admin: current_user)
    Rails.logger.info("[admin] user #{current_user.id} changed user #{user.id}'s pawns by #{amount} (now #{transaction.balance_after})")
    redirect_to admin_user_path(user, anchor: "pawns"),
                notice: "#{amount.positive? ? "Added" : "Took away"} #{helpers.pluralize(amount.abs, "pawn")}. " \
                        "#{user.name || "They"} now #{user.name ? "has" : "have"} #{transaction.balance_after}."
  rescue ActiveRecord::RecordInvalid => e
    redirect_to admin_user_path(user, anchor: "pawns"), alert: "Pawns not changed: #{e.record.errors.full_messages.to_sentence}."
  end
end
