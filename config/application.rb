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

    config.active_record.encryption.primary_key = ENV["ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY"]
    config.active_record.encryption.deterministic_key = ENV["ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY"]
    config.active_record.encryption.key_derivation_salt = ENV["ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT"]

    # The domain and resource folders in app/features only group files: their classes stay
    # top-level (Variant, not Catalog::Variant), so table names and associations are unchanged.
    Rails.autoloaders.main.collapse(
      Rails.root.join("app/features/*"),
      Rails.root.join("app/features/*/*")
    )

    config.paths["app/views"].concat(Dir[Rails.root.join("app/features/*/*/views")].sort)
    config.helpers_paths.concat(Dir[Rails.root.join("app/features/*/*")].sort)
    config.action_mailer.preview_paths << Rails.root.join("test/features/mailers/previews").to_s

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")
  end
end
