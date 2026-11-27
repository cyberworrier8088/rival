module PagesHelper
  # Cards in the home page hero deck. To give a game real content, create a
  # partial (e.g. "pages/home/cards/chess") and pass it as `partial:`.
  HERO_CARDS = [
    CardDeckHelper::Card.new(key: "chess", label: "Chess", icon: "home/chess-logo.svg", partial: "pages/home/cards/chess"),
    CardDeckHelper::Card.new(key: "connect-4", label: "Connect 4", icon: "home/connect-4-logo.svg", partial: "pages/home/cards/connect_four"),
    CardDeckHelper::Card.new(key: "2048", label: "2048", icon: "home/2048-logo.svg", partial: "pages/home/cards/game_2048"),
    CardDeckHelper::Card.new(key: "snake", label: "Snake", icon: "home/snake-logo.svg"),
    CardDeckHelper::Card.new(key: "wordle", label: "Wordle", icon: "home/wordle-logo.svg"),
    CardDeckHelper::Card.new(key: "more", label: "More games", glyph: "+", label_hidden: true)
  ].freeze

  def hero_cards = HERO_CARDS
end
