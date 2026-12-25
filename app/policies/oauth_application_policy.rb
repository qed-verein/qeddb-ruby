# Wer darf die OAuth2-/OpenID-Connect-Clients verwalten (/oauth/applications)?
# Wird für den Menüeintrag und in config/initializers/doorkeeper.rb
# (admin_authenticator) benutzt.
class OauthApplicationPolicy < ApplicationPolicy
  include PunditImplications
  include PolicyHelper

  define_implications({
                        by_admin: %i[index]
                      })

  def initialize(user_context, _object)
    super
    grant :by_admin if active_admin?(@user, @mode)
  end
end
