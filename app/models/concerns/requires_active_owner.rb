# Für Codes und Access Tokens von Doorkeeper: Falls jemand deaktiviert wird,
# antwortet Doorkeeper auf Anfragen mit bereits ausgestellten Codes und Tokens mit
# invalid_grant/invalid_token. Sonst käme ein 500er zurück, weil wir keine Person
# finden (resource_owner_from_access_token in doorkeeper_openid_connect.rb).
#
# Muss nach dem Mixin von Doorkeeper eingebunden werden, da es accessible? überschreibt.
module RequiresActiveOwner
  def accessible?
    super && Person.exists?(id: resource_owner_id, active: true)
  end
end
