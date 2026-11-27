module ChessHelper
  STOCKFISH_URL = "/engines/stockfish-10.0.2/stockfish.js".freeze
  START_PLACEMENT = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR".freeze
  FILES = %w[a b c d e f g h].freeze
  PIECE_NAMES = { "P" => "pawn", "N" => "knight", "B" => "bishop", "R" => "rook", "Q" => "queen", "K" => "king" }.freeze

  # piece is a code like "wP" / "bK" (matching the piece image names), or nil.
  ChessSquare = Data.define(:name, :piece, :dark) do
    # Kept in sync with squareLabel() in chess_game_controller.js.
    def label
      return "#{name}, empty" unless piece

      "#{name}, #{piece.start_with?("w") ? "white" : "black"} #{PIECE_NAMES.fetch(piece[1])}"
    end
  end

  # The 64 squares from a8 to h1 (white's view) for the piece placement
  # field of a FEN string.
  def chess_squares(placement = START_PLACEMENT)
    placement.split("/").each_with_index.flat_map do |row, index|
      rank = 8 - index
      cells = row.chars.flat_map { |char| char.match?(/\d/) ? [ nil ] * char.to_i : [ char ] }

      cells.each_with_index.map do |char, file|
        piece = char && "#{char == char.upcase ? "w" : "b"}#{char.upcase}"
        ChessSquare.new(name: "#{FILES[file]}#{rank}", piece:, dark: (file + rank).odd?)
      end
    end
  end

  def stockfish_url = STOCKFISH_URL
end
