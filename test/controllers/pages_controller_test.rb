require "test_helper"

class PagesControllerTest < ActionDispatch::IntegrationTest
  test "home renders the hero" do
    get root_path

    assert_response :success
    assert_select "h1#hero-title img[alt=Rival]"
    assert_select ".hero__tagline", text: "Teach a computer to play games."
    assert_select "a.btn--primary", text: /Start building/
  end

  test "hero deck renders one tab and panel per card with exactly one selected" do
    get root_path

    cards = PagesHelper::HERO_CARDS
    assert_select "[role=tablist][aria-label=Games]" do
      assert_select "[role=tab]", count: cards.size
      assert_select "[role=tab][aria-selected=true][tabindex='0']", count: 1
      assert_select "[role=tab][aria-selected=false][tabindex='-1']", count: cards.size - 1
    end
    assert_select "[role=tabpanel]", count: cards.size
    assert_select "[role=tabpanel]:not([hidden])", count: 1

    cards.each do |card|
      assert_select "#hero-deck-tab-#{card.key}[aria-controls=hero-deck-panel-#{card.key}]"
      assert_select "#hero-deck-panel-#{card.key}[aria-labelledby=hero-deck-tab-#{card.key}]"
    end
  end

  test "chess card renders the board, engine and controls" do
    get root_path

    assert_select "#hero-deck-panel-chess [data-controller=chess-game][data-chess-game-engine-url-value=?]", ChessHelper::STOCKFISH_URL do
      assert_select "[data-square]", count: 64
      assert_select "[data-square][tabindex='0']", count: 1
      assert_select ".chess__square .chess__piece:not([data-piece=''])", count: 32
      assert_select "input[type=radio][name=chess-difficulty]", count: 5
      assert_select "input[type=radio][name=chess-difficulty][checked]", count: 1
      assert_select "[aria-live=polite]"
    end
  end

  test "the Stockfish engine is served from public/" do
    assert File.exist?(Rails.public_path.join(ChessHelper::STOCKFISH_URL.delete_prefix("/")))
    assert File.exist?(Rails.public_path.join(ChessHelper::STOCKFISH_URL.delete_prefix("/").sub(/\.js\z/, ".wasm")))
  end

  test "card keys must be safe for element ids" do
    assert_raises(ArgumentError) { CardDeckHelper::Card.new(key: "bad key\"", label: "Bad") }
  end
end
