module ApplicationHelper
  # Site-wide navigation shown in the header. Anchors point at sections on the
  # home page so they work from any page.
  SITE_NAV = [
    { label: "How it works", anchor: "how-it-works" },
    { label: "FAQ", anchor: "faq" }
  ].freeze

  # People credited in the header. Add a `url:` to turn a handle into a link.
  CREDITS = [
    { handle: "shr", url: "https://hackclub.enterprise.slack.com/team/U078F3Q2007" },
    { handle: "cskartikey", url: "https://hackclub.enterprise.slack.com/team/U05F4B48GBF" }
  ].freeze

  # TODO: point at the real shop once it exists.
  SHOP_URL = "#".freeze

  # Hack Club links in the site footer.
  FOOTER_LINKS = [
    { label: "slack", url: "https://hackclub.com/slack" },
    { label: "clubs", url: "https://hackclub.com/clubs" },
    { label: "hackatime", url: "https://hackatime.hackclub.com" },
    { label: "privacy", url: "https://hackclub.com/privacy-and-terms" },
    { label: "fulfillment", url: "https://forms.hackclub.com/bounty" }
  ].freeze

  def footer_links = FOOTER_LINKS
  def site_nav = SITE_NAV
  def credits = CREDITS
  # Where the "Sign in" / "Start building" buttons go.
  def sign_in_url = signed_in? ? projects_path : login_path
  def shop_url = SHOP_URL

  # Renders "@handle", linked when a URL is configured.
  def credit_handle(credit)
    text = "@#{credit[:handle]}"
    if credit[:url].present?
      link_to text, credit[:url], class: "credit credit--link", rel: "noopener", target: "_blank"
    else
      tag.strong text, class: "credit"
    end
  end
end
