require 'test_helper'

# Doorkeeper und doorkeeper-openid_connect bringen ihre Texte nur auf Englisch
# mit. Die deutschen kommen aus doorkeeper-i18n und config/locales/doorkeeper.de.yml.
# Dieser Test fällt auf, wenn ein Gem-Update neue Texte ohne Übersetzung bringt.
class DoorkeeperTranslationsTest < ActiveSupport::TestCase
  GEMS = %w[doorkeeper doorkeeper-openid_connect].freeze

  # Texte zu Doorkeepers eigenem Modell brauchen wir nicht, wir benutzen OauthApplication
  IGNORED_PREFIXES = %w[activerecord.attributes.doorkeeper/ activerecord.errors.models.doorkeeper/].freeze

  test 'all texts of Doorkeeper are translated into German' do
    missing = english_keys.reject { |key| I18n.exists?(key, :de) }

    assert_empty missing, "Fehlende Übersetzungen, bitte in config/locales/doorkeeper.de.yml ergänzen:\n" \
                          "#{missing.join("\n")}"
  end

  private

  def english_keys
    keys = GEMS.flat_map do |gem|
      file = File.join(Gem.loaded_specs.fetch(gem).full_gem_path, 'config', 'locales', 'en.yml')
      flatten(YAML.load_file(file).fetch('en'))
    end
    keys.uniq.reject { |key| key.start_with?(*IGNORED_PREFIXES) || unoffered_scope?(key) }
  end

  # Texte für Scopes, die wir gar nicht anbieten (z.B. email), werden nie angezeigt
  def unoffered_scope?(key)
    return false unless key.start_with?('doorkeeper.scopes.')

    !Doorkeeper.config.scopes.exists?(key.delete_prefix('doorkeeper.scopes.'))
  end

  def flatten(hash, prefix = nil)
    hash.flat_map do |key, value|
      full_key = [prefix, key].compact.join('.')
      value.is_a?(Hash) ? flatten(value, full_key) : [full_key]
    end
  end
end
