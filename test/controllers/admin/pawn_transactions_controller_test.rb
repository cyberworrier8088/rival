require "test_helper"

class Admin::PawnTransactionsControllerTest < ActionDispatch::IntegrationTest
  test "admins add and take away pawns, with a reason" do
    sign_in_as sub: users(:boss).hca_id
    fiona = users(:fiona)

    post admin_user_pawn_transactions_path(fiona), params: { direction: "add", pawn_transaction: { amount: "12", reason: "Hours" } }
    assert_redirected_to admin_user_path(fiona, anchor: "pawns")
    assert_equal "Added 12 pawns. Fiona Hackworth now has 12.", flash[:notice]

    # Typing a negative number with "add" doesn't take away: the button decides.
    post admin_user_pawn_transactions_path(fiona), params: { direction: "subtract", pawn_transaction: { amount: "-2", reason: "Fix" } }
    assert_equal "Took away 2 pawns. Fiona Hackworth now has 10.", flash[:notice]

    assert_equal 10, fiona.reload.pawns
    assert_equal [ [ 12, users(:boss).id ], [ -2, users(:boss).id ] ], fiona.pawn_transactions.order(:id).pluck(:amount, :admin_id)

    get admin_user_path(fiona)
    assert_select "#pawns + .admin-pawns" do
      assert_select ".admin-pawns__count", text: /10 pawns/
      assert_select "tbody tr", count: 2
      assert_select ".admin-pawns__change--down", text: "−2"
    end
  end

  test "refuses nonsense and going below zero" do
    sign_in_as sub: users(:boss).hca_id
    fiona = users(:fiona)

    [ { amount: "abc", reason: "x" }, { amount: "0", reason: "x" }, { amount: "5", reason: "" }, { amount: "1e9", reason: "x" } ].each do |fields|
      post admin_user_pawn_transactions_path(fiona), params: { direction: "add", pawn_transaction: fields }
      assert_match(/\APawns not changed:/, flash[:alert], fields.inspect)
    end

    post admin_user_pawn_transactions_path(fiona), params: { direction: "subtract", pawn_transaction: { amount: "1", reason: "x" } }
    assert_match(/would leave them with -1 pawns/, flash[:alert])

    assert_equal 0, fiona.reload.pawns
    assert_equal 0, PawnTransaction.count
  end

  test "only admins" do
    sign_in_as sub: users(:fiona).hca_id
    post admin_user_pawn_transactions_path(users(:fiona)), params: { direction: "add", pawn_transaction: { amount: "999", reason: "me" } }
    assert_response :not_found
    assert_equal 0, users(:fiona).reload.pawns
  end
end
