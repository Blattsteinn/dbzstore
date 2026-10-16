# Retention policy for visit analytics (privacy page → "Data Retention"): full IPs are
# kept IP_RETENTION for abuse investigation, then masked (IPv4 /24, IPv6 /48 via
# Ahoy.mask_ip) and city/region/coordinates are dropped. Country, browser, device,
# referrer etc. stay, so dashboard analytics keep working. Runs daily (config/recurring.yml).
class PrunePersonalDataJob < ApplicationJob
  queue_as :default

  IP_RETENTION = 30.days

  def perform
    Ahoy::Visit.where(started_at: ...IP_RETENTION.ago)
               .where.not(ip: nil)
               .where.not("ip LIKE '%.0' OR ip LIKE '%::'") # already masked
               .find_each do |visit|
      visit.update_columns(ip: masked_ip(visit.ip), city: nil, region: nil, latitude: nil, longitude: nil)
    end
  end

  private

  # Older visits stored the client-controlled X-Forwarded-For value, which may not be an IP.
  def masked_ip(ip)
    Ahoy.mask_ip(ip)
  rescue IPAddr::InvalidAddressError
    nil
  end
end
