# Visit IPs come from Ahoy's default, request.remote_ip — the real visitor now that
# Railway's proxy range is trusted (config/application.rb). The old override took the
# first X-Forwarded-For entry, which the client controls. IPs are masked after
# PrunePersonalDataJob::IP_RETENTION (see docs/security.md, "Personal data retention").
class Ahoy::Store < Ahoy::DatabaseStore
end

# set to true for JavaScript tracking
Ahoy.api = false

# set to true for geocoding (and add the geocoder gem to your Gemfile)
# we recommend configuring local geocoding as well
# see https://github.com/ankane/ahoy#geocoding
Ahoy.geocode = false