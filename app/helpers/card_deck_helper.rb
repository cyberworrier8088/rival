module CardDeckHelper
  # One card in a `shared/card_deck`. Each card gets a tab and a panel; the
  # panel body is rendered from `partial` with the card passed as `card:`.
  #
  #   key          - unique, URL-safe identifier (used in element ids)
  #   label        - tab label, also used as the accessible name
  #   icon         - asset path of the tab icon (optional)
  #   glyph        - short text shown instead of an icon, e.g. "+" (optional)
  #   label_hidden - keep the label for screen readers only
  #   partial      - view partial rendered inside the card
  Card = Data.define(:key, :label, :icon, :glyph, :label_hidden, :partial) do
    def initialize(key:, label:, icon: nil, glyph: nil, label_hidden: false, partial: "shared/card_deck/placeholder")
      raise ArgumentError, "invalid card key: #{key.inspect}" unless key.to_s.match?(/\A[a-z0-9-]+\z/)

      super
    end
  end
end
