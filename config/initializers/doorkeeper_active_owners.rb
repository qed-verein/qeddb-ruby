# Falls jemand deaktiviert wird, antwortet doorkeeper jetzt auf
# Anfragen aus bestehenden Sessions mit invalid_token/invalid_grant.
# Sonst käme ein 500er zurück, weil wir keinen user finden.
module DoorkeeperActiveOwners
  def accessible?
    super && Person.exists?(id: resource_owner_id, active: true)
  end
end

Rails.application.config.to_prepare do
  Doorkeeper.config.access_token_model.prepend(DoorkeeperActiveOwners)
  Doorkeeper.config.access_grant_model.prepend(DoorkeeperActiveOwners)
end
