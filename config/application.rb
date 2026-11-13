require_relative "boot"

require "rails/all"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module AccountRift
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Railway's edge proxy connects from 100.64.0.0/10 (shared address space), which Rails
    # doesn't trust by default, so request.remote_ip was the proxy (100.64.0.x), not the
    # visitor. Trusting it makes remote_ip the real client from X-Forwarded-For.
    config.action_dispatch.trusted_proxies =
      ActionDispatch::RemoteIp::TRUSTED_PROXIES + [ IPAddr.new("100.64.0.0/10") ]

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])
    config.generators { |g| g.helper false }

    # app/models/catalog and app/models/sales only group files: their classes stay
    # top-level (Variant, not Catalog::Variant), so table names and associations are unchanged.
    Rails.autoloaders.main.collapse(
      Rails.root.join("app/models/catalog"),
      Rails.root.join("app/models/sales")
    )

    # Active Record encryption (Serial#code - the codes we sell). There is no credentials
    # file, so the keys come from the environment; generate a set with
    # `bin/rails db:encryption:init`. LOSING THE PRODUCTION KEYS LOSES EVERY CODE - see
    # docs/deployment.md. Development and test fall back to fixed, non-secret keys so
    # they work without setup. (The Docker build has no secrets: SECRET_KEY_BASE_DUMMY.)
    encryption_keys = {
      primary_key:         ENV["ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY"].presence,
      deterministic_key:   ENV["ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY"].presence,
      key_derivation_salt: ENV["ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT"].presence
    }
    if Rails.env.production? && ENV["SECRET_KEY_BASE_DUMMY"].blank?
      missing = encryption_keys.select { |_name, value| value.nil? }.keys
      if missing.any?
        raise "Missing ACTIVE_RECORD_ENCRYPTION_* variables: #{missing.map { |name| name.to_s.upcase }.join(', ')}"
      end
    end
    config.active_record.encryption.primary_key         = encryption_keys[:primary_key]         || "dev-and-test-only-primary-key-00"
    config.active_record.encryption.deterministic_key   = encryption_keys[:deterministic_key]   || "dev-and-test-only-deterministic0"
    config.active_record.encryption.key_derivation_salt = encryption_keys[:key_derivation_salt] || "dev-and-test-only-derivation-salt"
    # Rows written before encryption (and during the deploy that introduced it) are still
    # readable as plain text. `rake serials:encrypt` / the EncryptSerialCodes migration
    # encrypts them; once `rake serials:encryption_status` reports 0 plain rows in
    # production this can be set to false.
    config.active_record.encryption.support_unencrypted_data = true

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")
  end
end
