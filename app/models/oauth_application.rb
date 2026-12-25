# Eine Anwendung (OAuth2-/OpenID-Connect-Client), die sich über die QEDDB
# einloggen darf.
class OauthApplication < ApplicationRecord
  include ::Doorkeeper::Orm::ActiveRecord::Mixins::Application

  # Wir wollen "Out-of-Band"-Redirect-URI (urn:ietf:wg:oauth:2.0:oob) verbieten,
  # da das veraltet (RFC 8252) und anfällig fürs Fischen ist.
  validate :no_out_of_band_redirect_uri

  # Nur vertrauliche Clients (mit Client Secret). Öffentliche Clients sind für
  # Anwendungen gedacht, die kein Secret geheim halten können (reine
  # JavaScript-Apps, Mobile Apps). Unsere Anwendungen laufen alle auf Servern,
  # ein öffentlicher Client entstünde also nur versehentlich und bekäme dann
  # Tokens ohne Secret. Wenn das hier wegfällt, muss unsere gesamte Config
  # nochmal auf Sicherheit überprüft werden.
  validates :confidential, inclusion: { in: [true] }

  # Eine leere Liste hier würde einem Zugriff auf alles entsprechen.
  validates :scopes, presence: true

  # Ohne openid gibt es kein ID-Token und keinen Zugriff auf /oauth/userinfo
  validate :openid_scope_included

  private

  def no_out_of_band_redirect_uri
    return unless redirect_uri.to_s.split.any? { |uri| Doorkeeper::OAuth::Helpers::URIChecker.oob_uri?(uri) }

    errors.add(:redirect_uri, :forbidden_uri)
  end

  def openid_scope_included
    return if scopes.blank? || scopes.exists?('openid')

    errors.add(:scopes, :openid_missing)
  end
end
