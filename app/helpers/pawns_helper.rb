module PawnsHelper
  # The black pawn, the shop's currency.
  def pawn_icon(**options)
    image_tag "chess/bP.svg", alt: "", width: 45, height: 45, **options, class: class_names("pawn-icon", options[:class])
  end

  # "🨅 12" with "12 pawns" for screen readers.
  def pawn_amount(count, **options)
    tag.span(class: class_names("pawn-amount", options.delete(:class)), **options) do
      safe_join([ pawn_icon(aria: { hidden: true }), tag.span(number_with_delimiter(count), aria: { hidden: true }),
                  tag.span(pluralize(number_with_delimiter(count), "pawn"), class: "sr-only") ])
    end
  end
end
