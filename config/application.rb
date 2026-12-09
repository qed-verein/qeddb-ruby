require_relative 'boot'

require 'rails/all'

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module QeddbRuby
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.0

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    config.active_record.default_timezone = :utc
    config.time_zone = 'Europe/Berlin'

    # Allow us to override the validation message via the translations. By
    # default ruby will always include the attribute name. This doesn't make
    # sense in a few corner cases (e.g. terms of service)
    config.active_model.i18n_customize_full_message = true

    default_url_options = {
      host: ENV['RAILS_HTTP_HOST'] || 'localhost',
      port: ENV['RAILS_HTTP_PORT'] || 3000,
      protocol: ENV['RAILS_HTTP_PROTOCOL'] || 'http'
    }
    config.action_controller.default_url_options = default_url_options
    config.action_mailer.default_url_options = default_url_options

    config.lock_event_after_end = 3.years
    config.max_deferred_payment = 2.years
    config.membership_fee	= 5
    config.external_surcharge	= 15
    config.qed_name             = ENV['QED_NAME'] || 'Quod Erat Demonstrandum e.V.'
    config.qed_address          = ENV.fetch('QED_ADDRESS', nil)
    config.qed_homepage         = ENV['QED_HOMEPAGE'] || 'qed-verein.de'
    config.qed_vorstand         = ENV.fetch('QED_VORSTAND', nil)
    config.admin_email_address  = ENV['QEDDB_ADMIN_EMAIL']       || 'admin@example.com'
    config.system_email_address = ENV['QEDDB_SYSTEM_EMAIL']      || 'qeddb@example.com'
    config.database_title       = ENV['QEDDB_TITLE']             || 'QED-Datenbank'
    config.mailinglist_domain   = ENV['QEDDB_EMAIL_DOMAIN']      || 'lists.example.com'
    config.banking_link         = ENV['QEDDB_BANKING_LINK']      || 'example.com/bankaccount'
    config.underage_formular    = ENV['QEDDB_UNDERAGE_FORMULAR'] || 'example.com/underageformular'
    config.iban 								= 'DE34762500000009344508'
    config.bic 									= 'BYLADEM1SFU'
    config.banking_name 				= 'QED-Verein'
    config.creditor_id 					= ENV['QEDDB_CREDITOR_ID'] || 'DE12QED1234EXAKT18'
    config.kassier_email_address = ENV['QEDDB_KASSIER_EMAIL'] || 'kassier@example.com'
    config.version_log_period = ENV['QEDDB_VERSION_LOG_PERIOD'] ? ENV['QEDDB_VERSION_LOG_PERIOD'].to_i : 3.years
    config.vcard_uid_namespace = ENV['QEDDB_VCARD_UID_NAMESPACE'] || 'fde3fe60-2af0-43a2-8d9f-29e89c684956'
  end
end
