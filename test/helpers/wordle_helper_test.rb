require "test_helper"

class WordleHelperTest < ActionView::TestCase
  WORDS = Rails.root.join("app/assets/data/wordle_words.txt").read.split("\n")

  test "the word list is lowercase five-letter words without duplicates" do
    assert_operator WORDS.size, :>, 5000
    assert WORDS.all? { |word| word.match?(/\A[a-z]{5}\z/) }
    assert_equal WORDS.size, WORDS.uniq.size
  end

  test "the word list is ordered most common first" do
    assert_operator WORDS.index("about"), :<, WORDS.index("zygon") || WORDS.size
    assert_includes WORDS.first(200), "house"
  end
end
