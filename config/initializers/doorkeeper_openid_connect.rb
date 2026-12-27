# OIDC-spezifische Einstellungen

# Die ID-Tokens werden mit einem RSA-Schlüssel signiert, dessen öffentlicher
# Teil unter /oauth/discovery/keys veröffentlicht wird.
# Für einen Schlüsselwechsel mehrere Dateien mit Komma getrennt angeben: die
# erste signiert, die übrigen werden noch veröffentlicht, damit bereits
# ausgestellte Tokens gültig bleiben.
# In Entwicklung und Tests wird bei Bedarf ein Schlüssel in tmp/ erzeugt.
oidc_signing_keys =
  if (files = ENV['QEDDB_OIDC_SIGNING_KEY_FILE'].presence)
    files.split(',').map { |file| File.read(file.strip) }
  elsif Rails.env.local?
    file = Rails.root.join('tmp', "oidc_signing_key.#{Rails.env}.pem")
    unless file.exist?
      FileUtils.mkdir_p(file.dirname)
      File.write(file, OpenSSL::PKey::RSA.generate(2048).to_pem, perm: 0o600)
    end
    [file.read]
  else
    raise 'QEDDB_OIDC_SIGNING_KEY_FILE ist nicht gesetzt (siehe config/initializers/doorkeeper_openid_connect.rb)'
  end

# Muss exakt mit der URL übereinstimmen, unter der die QEDDB von außen
# erreichbar ist (z.B. https://qeddb.qed-verein.de), sonst lehnen Clients die
# Tokens ab. Daher in Produktion explizit über QEDDB_OIDC_ISSUER setzen.
Rails.application.config.oidc_issuer =
  if (issuer = ENV['QEDDB_OIDC_ISSUER'].presence)
    issuer.delete_suffix('/')
  elsif Rails.env.local?
    options = Rails.application.config.action_controller.default_url_options
    "#{options[:protocol]}://#{options[:host]}:#{options[:port]}"
  else
    raise 'QEDDB_OIDC_ISSUER ist nicht gesetzt (siehe config/initializers/doorkeeper_openid_connect.rb)'
  end

# Die Endpoints im Discovery-Dokument benutzen default_url_options (RAILS_HTTP_*, siehe
# config/application.rb). Passen die nicht zum Issuer, scheitert jeder Login.
if Rails.env.production?
  options = Rails.application.config.action_controller.default_url_options
  base_url = "#{options[:protocol]}://#{options[:host]}:#{options[:port]}"
  issuer_uri = URI.parse(Rails.application.config.oidc_issuer)
  base_uri = URI.parse(base_url)
  unless %i[scheme host port].all? { |part| issuer_uri.public_send(part) == base_uri.public_send(part) }
    raise "QEDDB_OIDC_ISSUER (#{issuer_uri}) passt nicht zu RAILS_HTTP_PROTOCOL, RAILS_HTTP_HOST und " \
          "RAILS_HTTP_PORT (#{base_url}), siehe README.md"
  end
end

Doorkeeper::OpenidConnect.configure do
  issuer Rails.application.config.oidc_issuer
  signing_key oidc_signing_keys
  subject_types_supported [:public]

  resource_owner_from_access_token do |access_token|
    Person.find_by(id: access_token.resource_owner_id, active: true)
  end

  auth_time_from_session do |session, _request|
    # Wird im SessionsController gesetzt
    session[:auth_time]
  end

  # Für den Claim auth_time im ID-Token. Pflicht, wenn der Client max_age mitschickt.
  auth_time_from_access_token(&:auth_time)

  reauthenticate_resource_owner do |_resource_owner, _return_to|
    # Z.B. bei prompt="login select_account" ginge es nach dem Login nicht weiter. Dann
    # nicht ausloggen, ohne Redirect bekommt die Anwendung den Fehler login_required.
    next unless OidcReturnUrl.resumable?(request)

    logout
    session[:return_to_url] = OidcReturnUrl.for(request)
    redirect_to login_path
  end

  # prompt auch beachten, wenn der Client den Scope openid vergisst
  apply_prompt_to_non_oidc_requests true

  # Jede Person hat nur einen Account. Ohne Redirect antwortet der Server
  # gemäß Standard mit dem Fehler account_selection_required.
  select_account_for_resource_owner { |_resource_owner, _return_to| nil }

  # Muss stabil sein -> id ist korrekte Wahl
  subject do |resource_owner, _application|
    resource_owner.id.to_s
  end

  # Abmelden über die QEDDB (beendet nur die Session in der QEDDB)
  end_session_endpoint do
    logout_url
  end

  claims do
    # Alles steht im ID-Token und unter /oauth/userinfo, da manche Clients nur
    # eines von beiden auswerten (Standard des Gems wäre nur userinfo).
    both = %i[id_token user_info]

    # profile: Accountname (als Kennung) und voller Name (zur Anzeige)
    claim(:preferred_username, scope: :profile, response: both) { |person, _, _| person.account_name }
    claim(:name, scope: :profile, response: both) { |person, _, _| person.full_name }

    # email: Platzhalter, NICHT die echte Adresse. Manche Clients (z.B. Drupal)
    # verlangen eine eindeutige Adresse pro Account. Die QEDDb garantiert das nicht.
    claim(:email, scope: :email, response: both) { |person, _, _| "person-#{person.id}@qed.oidc.invalid" }

    # membership: Ist die Person derzeit Vereinsmitglied?
    claim(:qed_member, scope: :membership, response: both) { |person, _, _| person.member? }

    # groups: feste Rollen statt Gruppentitel, damit nur das Nötige rausgeht
    # (keine Veranstaltungsgruppen o.ä.)
    # Die Anwendungen bilden diese auf ihre eigenen Rollen ab.
    #   admins         Webmaster
    #   board_members  Vorstand
    #   members        derzeit Vereinsmitglied
    #   externals      derzeit kein Vereinsmitglied
    claim(:groups, scope: :groups, response: both) do |person|
      groups = []
      groups << 'admins' if person.admin?
      groups << 'board_members' if person.board_member?
      groups << (person.member? ? 'members' : 'externals')
    end

    # events: Veranstaltungen, zu denen die Person angemeldet ist
    # (ausstehend oder bestätigt)
    claim(:events, scope: :events, response: both) do |person|
      person.participated_events.reorder(:start).map { |event| { id: event.id, title: event.title } }
    end
  end
end
