# Receives the browser's Content-Security-Policy violation reports (policy.report_uri)
# and writes them to the log, so a blocked script/style or an injection attempt is visible
# outside the visitor's console. Stores nothing. Rate-limited in rack_attack.rb.
class CspReportsController < ActionController::Base
  MAX_BYTES = 8.kilobytes
  FIELDS = %w[document-uri violated-directive effective-directive blocked-uri source-file line-number].freeze

  skip_forgery_protection # sent by the browser itself, without a CSRF token
  skip_before_action :track_ahoy_visit, raise: false

  def create
    report = JSON.parse(request.body.read(MAX_BYTES).to_s)
    report = report["csp-report"] if report.is_a?(Hash) && report["csp-report"].is_a?(Hash)

    if report.is_a?(Hash)
      details = report.slice(*FIELDS).transform_values { |value| value.to_s.truncate(300) }
      Rails.logger.warn("CSP violation: #{details.to_json}")
    end
    head :no_content
  rescue JSON::ParserError
    head :no_content
  end
end
