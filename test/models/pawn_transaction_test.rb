require "test_helper"

class PawnTransactionTest < ActiveSupport::TestCase
  test "applying changes the balance and records it" do
    user = users(:fiona)

    PawnTransaction.apply!(user:, amount: 12, reason: "  Hours on   Knight Rider ", admin: users(:boss))
    transaction = PawnTransaction.apply!(user:, amount: -5, reason: "Oops", admin: users(:boss))

    assert_equal 7, user.reload.pawns
    assert_equal [ -5, 7, "Oops", users(:boss) ], transaction.values_at(:amount, :balance_after, :reason, :admin)
    assert_equal "Hours on Knight Rider", user.pawn_transactions.order(:id).first.reason
  end

  test "can't take anyone below zero" do
    user = users(:fiona)
    PawnTransaction.apply!(user:, amount: 3, reason: "x")

    error = assert_raises(ActiveRecord::RecordInvalid) { PawnTransaction.apply!(user:, amount: -4, reason: "too many") }
    assert_match(/would leave them with -1 pawns. They only have 3/, error.message)
    assert_equal 3, user.reload.pawns
    assert_equal 1, user.pawn_transactions.count
  end

  test "needs a real, non-zero amount and a reason" do
    [ [ 0, "x" ], [ nil, "x" ], [ 1.5, "x" ], [ PawnTransaction::MAX_ADJUSTMENT + 1, "x" ], [ 1, " " ] ].each do |amount, reason|
      assert_raises(ActiveRecord::RecordInvalid, "#{amount.inspect} / #{reason.inspect}") do
        PawnTransaction.apply!(user: users(:fiona), amount:, reason:)
      end
    end
    assert_equal 0, users(:fiona).reload.pawns
  end

  test "the database won't hold a negative balance either" do
    assert_raises(ActiveRecord::StatementInvalid) { users(:fiona).update_columns(pawns: -1) }
  end
end
