# GDPR data minimisation: analytics keep only country, OS, device type, landing page and
# the anonymous visitor token. Everything else Ahoy used to collect is deleted for good.
class MinimizeAhoyVisits < ActiveRecord::Migration[8.1]
  COLUMNS = {
    app_version: :string, browser: :string, city: :string,
    ip: :string, latitude: :float, longitude: :float, os_version: :string,
    platform: :string, referrer: :text, referring_domain: :string, region: :string,
    user_agent: :text, utm_campaign: :string, utm_content: :string, utm_medium: :string,
    utm_source: :string, utm_term: :string
  }.freeze

  def up
    # Old landing pages are full URLs and may include query strings with tracking IDs;
    # keep the path only, like the new tracking does.
    execute <<~SQL
      UPDATE ahoy_visits
      SET landing_page = COALESCE(
        NULLIF(regexp_replace(regexp_replace(landing_page, '[?#].*$', ''), '^https?://[^/]*', ''), ''),
        '/'
      )
      WHERE landing_page IS NOT NULL
    SQL
    COLUMNS.each_key { |column| remove_column :ahoy_visits, column }
  end

  def down
    COLUMNS.each { |column, type| add_column :ahoy_visits, column, type }
  end
end
