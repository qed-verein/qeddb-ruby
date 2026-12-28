# Sorcery prüft nur beim Login, ob ein Account aktiv ist. Wird eine Person
# deaktiviert, würden ihre laufenden Sessions sonst weiter funktionieren.
module RejectInactiveSessions
  protected

  def login_from_session
    user = super
    return user if user.nil? || user.active_for_authentication?

    reset_sorcery_session
    @current_user = nil
  end
end

# Nicht nur im ApplicationController, da die Controller von Doorkeeper direkt von
# ActionController::Base erben.
ActiveSupport.on_load(:action_controller_base) { prepend RejectInactiveSessions }
