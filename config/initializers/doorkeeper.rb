# Doorkeeper-Einstellungen, die OAuth2-spezifisch sind
# Momentan erlauben wir nur eigene OIDC-Clients und vertrauen ihnen daher.
# Sollte sich das Ändern, muss diese Config genau durchgegangen werden.

# Alle Redirect-URIs von Clients müssen auf dieser Domain oder einer ihrer
# Subdomains liegen. Dadurch kann auch ein falsch angelegter Client keine
# Authorization Codes an fremde Server schicken.
Rails.application.config.oidc_redirect_domain = ENV.fetch('QEDDB_OIDC_REDIRECT_DOMAIN', 'qed-verein.de')

Doorkeeper.configure do
  orm :active_record

  # Eigene Klasse für Clients um restriktiver sein zu können
  application_class 'OauthApplication'

  # Eigene Klassen für Codes und Tokens, damit die von deaktivierten Personen
  # ungültig sind (RequiresActiveOwner)
  access_grant_class 'OauthAccessGrant'
  access_token_class 'OauthAccessToken'

  # Wer ist gerade angemeldet?
  resource_owner_authenticator do
    next current_user if logged_in?

    # Return url nur setzen, wenn sie nicht-leer ist.
    if (return_url = OidcReturnUrl.for(request))
      session[:return_to_url] = return_url
      flash[:notice] = t('sessions.login_required')
    end
    redirect_to login_path
    nil
  end

  # Wer Clients verwalten darf, steht in OauthApplicationPolicy.
  # Doorkeepers Controller kennen Pundit nicht, daher die Policy direkt.
  admin_authenticator do
    if logged_in?
      user_context = ApplicationController::UserContext.new(current_user, session[:mode])
      unless OauthApplicationPolicy.new(user_context, OauthApplication).index?
        # Wie ApplicationController#access_denied_handler
        flash[:alert] = t('sessions.access_denied')
        redirect_to root_path
      end
    else
      session[:return_to_url] = request.fullpath
      redirect_to login_path
    end
  end

  # Zusätzliche Absicherung zu resource_owner_authenticator: nur aktive Personen
  # bekommen Tokens
  authorize_resource_owner_for_client do |_client, resource_owner|
    resource_owner.nil? || resource_owner.active_for_authentication?
  end

  # Fehler (z.B. nicht erlaubte Scopes) gehen per Redirect
  # an die Anwendung zurück, wie in RFC 6749 vorgesehen, sobald deren
  # Redirect-URI geprüft ist. Bei unbekanntem Client oder Redirect-URI zeigt die
  # QEDDB selbst eine Fehlerseite.
  handle_auth_errors :redirect

  # Wir brauchen nur den Authorization Code Flow (Implicit und Password sind unsicher)
  grant_flows %w[authorization_code]

  # PKCE ist für öffentliche Clients (ohne Secret) Pflicht. Die erlaubt
  # OauthApplication zwar nicht, das kostet aber nichts. Vertrauliche Clients
  # können PKCE zusätzlich benutzen.
  force_pkce
  # "plain" bietet keinen Schutz, wenn der Code abgefangen wird
  pkce_code_challenge_methods %w[S256]

  # Codes sind nur einmal und kurz gültig. Access Tokens werden nur für
  # /oauth/userinfo benötigt, daher kurze Laufzeit und keine Refresh Tokens:
  # die Anwendungen verwalten ihre Sessions selbst.
  authorization_code_expires_in 5.minutes
  access_token_expires_in 15.minutes
  revoke_previous_authorization_code_token

  # Zeitpunkt des Logins, wird vom Code ans Token weitergegeben
  custom_access_token_attributes [:auth_time]

  # Doorkeeper übernimmt custom_access_token_attributes aus den URL-Parametern. Der
  # Zeitpunkt des Logins muss aber aus der Session kommen, sonst könnte man ihn mit
  # ?auth_time=... fälschen. Ein übergebener Wert wird daher immer überschrieben.
  before_successful_authorization do |controller, context|
    # Beim Einlösen des Codes (/oauth/token) gibt es weder pre_auth noch Session
    pre_auth = context&.pre_auth
    pre_auth.custom_access_token_attributes[:auth_time] = controller.session[:auth_time] if pre_auth
  end

  # Tokens und Client Secrets werden nur gehasht gespeichert. Das Secret wird
  # nur einmal direkt nach dem Anlegen eines Clients angezeigt.
  hash_token_secrets
  hash_application_secrets

  # Scopes: openid ist für jeden Client Pflicht (siehe OauthApplication), der Rest
  # optional. Fragt ein Client trotzdem ohne openid an, bekommt er kein ID-Token und
  # keinen Zugriff auf /oauth/userinfo. Ein Scope pro Art von Daten,
  # damit jede Anwendung nur bekommt, was sie braucht. Die Client-Verwaltung
  # legt fest, welche scopes ein client anfragen darf. Der Inhalt der Scopes
  # wird in doorkeeper_openid_connect.rb festgelegt.
  default_scopes :openid
  optional_scopes :profile, :email, :membership, :groups, :events
  enforce_configured_scopes

  # Nur Redirects per HTTPS auf unsere eigene Domain (und in Entwicklung und Tests
  # localhost).
  forbid_redirect_uri do |uri|
    domain = Rails.application.config.oidc_redirect_domain
    host = uri.host.to_s.downcase
    allowed = uri.scheme == 'https' && (host == domain || host.end_with?(".#{domain}"))
    allowed ||= %w[http https].include?(uri.scheme) && %w[localhost 127.0.0.1].include?(host) if Rails.env.local?
    !allowed
  end

  # Wir testen das für prod bereits strenger in forbid_redirect_uri. Der default hier würde
  # aber tests kaputt machen.
  force_ssl_in_redirect_uri false

  # Alle Clients sind interne Anwendungen und vertraulich (siehe OauthApplication),
  # daher kein Bestätigungsdialog.
  skip_authorization do |_resource_owner, client|
    client.application.confidential?
  end

  # Clients dürfen nur ihre eigenen Tokens prüfen, fremde Tokens grundsätzlich nicht.
  allow_token_introspection do |token, authorized_client, _authorized_token|
    authorized_client.present? && token&.application == authorized_client
  end
end

# Die Client-Verwaltung zeigt Fehlermeldungen mit String#capitalize an, das alles
# außer dem ersten Buchstaben kleinschreibt ("nur https-adressen auf unserer
# domain"). Für deutsche Substantive nur den ersten Buchstaben großschreiben.
module DoorkeeperGermanErrorMessages
  def doorkeeper_errors_for(object, method)
    return if object.errors[method].blank?

    safe_join(object.errors[method].map { |msg| content_tag(:span, msg.upcase_first, class: 'invalid-feedback') })
  end
end

Rails.application.config.to_prepare do
  Doorkeeper::DashboardHelper.prepend(DoorkeeperGermanErrorMessages)
end
