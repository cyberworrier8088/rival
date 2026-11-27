#!/usr/bin/env ruby
# Builds app/assets/data/wordle_words.txt, the word list for the Wordle card:
# five-letter English words, one per line, most common first, with offensive
# words removed. Run it from the app root when the sources should be refreshed:
#
#   ruby script/build_wordle_words.rb
#
# Sources (see app/assets/data/README.md for licences):
#   - ENABLE word list (public domain): which words are allowed.
#   - hermitdave/FrequencyWords en_50k (MIT): how common they are.
#   - words/cuss (MIT) and LDNOOBW (CC BY 4.0): words to leave out.
#
# Only counts are printed, never the removed words.

require "open-uri"

SOURCES = {
  enable: "https://raw.githubusercontent.com/dolph/dictionary/master/enable1.txt",
  frequency: "https://raw.githubusercontent.com/hermitdave/FrequencyWords/master/content/2018/en/en_50k.txt",
  cuss: "https://raw.githubusercontent.com/words/cuss/main/index.js",
  ldnoobw: "https://raw.githubusercontent.com/LDNOOBW/List-of-Dirty-Naughty-Obscene-and-Otherwise-Bad-Words/master/en"
}.freeze
OUTPUT = File.expand_path("../app/assets/data/wordle_words.txt", __dir__)
WORD = /\A[a-z]{5}\z/

def fetch(url)
  URI.parse(url).open(read_timeout: 30, &:read).force_encoding("UTF-8")
end

words = fetch(SOURCES[:enable]).split.map(&:downcase).select { |w| w.match?(WORD) }.uniq

# "word count" lines, most frequent first.
rank = {}
fetch(SOURCES[:frequency]).each_line do |line|
  word = line.split.first.to_s.downcase
  rank[word] ||= rank.size if word.match?(WORD)
end

# Blocklist: every cuss entry rated 1 ("maybe") or 2 ("likely") profane, plus
# all of LDNOOBW. Multi-word phrases can't match a single word, so skip them.
cuss = fetch(SOURCES[:cuss]).scan(/^\s*['"]?([a-z][a-z' -]*?)['"]?:\s*([0-2]),?\s*$/i)
blocked = cuss.select { |_, rating| rating.to_i >= 1 }.map { |word, _| word.downcase }
blocked += fetch(SOURCES[:ldnoobw]).lines.map { |l| l.strip.downcase }
blocked = blocked.reject { |w| w.include?(" ") || w.empty? }.to_set
# Exact matches and simple inflections of shorter entries. (Matching inside
# words is deliberately not done: it removes innocent words such as "canal",
# "scrap" and "spice".)
offensive = lambda do |word|
  blocked.include?(word) ||
    [ word.delete_suffix("s"), word.delete_suffix("es"), word.delete_suffix("y"),
      word.delete_suffix("ed"), word.delete_suffix("er") ].any? { |base| base != word && blocked.include?(base) }
end

kept, removed = words.partition { |w| !offensive.(w) }
ranked, unranked = kept.partition { |w| rank.key?(w) }
list = ranked.sort_by { |w| rank[w] } + unranked.sort

File.write(OUTPUT, list.join("\n") + "\n")
puts "ENABLE five-letter words: #{words.size}"
puts "Removed as offensive:     #{removed.size}"
puts "Written:                  #{list.size} (#{ranked.size} ranked by frequency) → #{OUTPUT}"
