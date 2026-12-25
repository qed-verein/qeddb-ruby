# Doorkeeper übernimmt custom_access_token_attributes aus den URL-Parametern. Der
# Zeitpunkt des Logins muss aber aus der Session kommen, sonst könnte man ihn mit
# ?auth_time=... fälschen. Ein übergebener Wert wird daher immer überschrieben.
module DoorkeeperAuthTimeFromSession
  private

  def pre_auth_params
    super.merge(auth_time: session[:auth_time])
  end
end

Rails.application.config.to_prepare do
  Doorkeeper::AuthorizationsController.prepend(DoorkeeperAuthTimeFromSession)
end
