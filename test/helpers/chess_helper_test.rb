require "test_helper"

class ChessHelperTest < ActionView::TestCase
  test "start position has 64 squares from a8 to h1 with 32 pieces" do
    squares = chess_squares

    assert_equal 64, squares.size
    assert_equal %w[a8 h1], [ squares.first.name, squares.last.name ]
    assert_equal 32, squares.count(&:piece)
    assert_equal "bR", squares.first.piece
    assert_equal "wK", squares.find { |square| square.name == "e1" }.piece
  end

  test "square colours follow the board (a1 dark, h1 light)" do
    squares = chess_squares.index_by(&:name)

    assert squares["a1"].dark
    assert_not squares["h1"].dark
    assert_not squares["a8"].dark
  end

  test "labels describe the square and piece" do
    squares = chess_squares.index_by(&:name)

    assert_equal "e1, white king", squares["e1"].label
    assert_equal "g8, black knight", squares["g8"].label
    assert_equal "e4, empty", squares["e4"].label
  end

  test "expands empty-square digits in custom placements" do
    squares = chess_squares("4k3/8/8/8/8/8/8/4K3")

    assert_equal 64, squares.size
    assert_equal %w[e1 e8], squares.select(&:piece).map(&:name).sort
  end
end
