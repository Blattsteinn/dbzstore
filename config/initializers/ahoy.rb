# Privacy-first analytics (see docs/security-vulnerabilities.md #14 and the privacy page).
#
# We keep only: country, OS, device type (Mobile/Desktop/Tablet), landing page (path, no query string), an anonymous visitor
# token and the "Viewed product(s)" events. We never store IPs, user agents, browsers,
# exact devices, referrers, UTM tags, city or coordinates.
#
# Cookieless: Ahoy sets no analytics cookies. visitor_token is a UUID hash of the
# shortened IP (IPv4 /24, IPv6 /48) + user agent, so unique visitors still work.
class Ahoy::Store < Ahoy::DatabaseStore
  def track_visit(data)
    super(minimize(data))
  end

  private

  # The IP is only used for the country lookup (local MaxMind file) and then dropped.
  def minimize(data)
    {
      visit_token: data[:visit_token],
      visitor_token: data[:visitor_token],
      started_at: data[:started_at],
      os: data[:os],
      device_type: data[:device_type],
      country: country_for(data[:ip]),
      landing_page: path_only(data[:landing_page])
    }.compact
  end

  def country_for(ip)
    return if ip.blank? || ip == "127.0.0.1" || ip == "::1"

    Geocoder.search(ip).first&.country.presence
  rescue => e
    Rails.logger.warn "[Ahoy] Country lookup failed: #{e.class}"
    nil
  end

  # Query strings can carry tracking IDs, so keep the path only.
  def path_only(url)
    return if url.blank?

    URI.parse(url).path.presence
  rescue URI::InvalidURIError
    nil
  end
end

# JavaScript tracking is off; visits are tracked server-side.
Ahoy.api = false

# No analytics cookies (ahoy_visitor / ahoy_visit).
Ahoy.cookies = :none

# Country comes from our own lookup in Ahoy::Store#track_visit (no IP is stored).
Ahoy.geocode = false
