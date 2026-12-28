require 'digest'
require 'json'
require 'jwt'
require 'rack'
require 'rack/mock_request'
require 'securerandom'

# Testclient für den Login per OpenID Connect. Nur in der Entwicklung, wird in
# config.ru unter /oidc_test eingehängt und benutzt den Client "testclient" aus
# den Fixtures.
#
# /oidc_test leitet wie eine echte Anwendung zum Login weiter, /oidc_test/callback
# löst den Code ein und zeigt die geprüften Claims des ID-Tokens und die Antwort
# des Userinfo-Endpoints. URL-Parameter werden an /oauth/authorize weitergegeben,
# z.B. /oidc_test?scope=openid+groups&prompt=login
class OidcTestClient
  CLIENT_ID = 'testclient'.freeze
  CLIENT_SECRET = 'testsecret'.freeze
  ALL_SCOPES = 'openid profile email membership groups events'.freeze

  STYLE = <<~CSS.freeze
    :root { color-scheme: light; }
    body { background: #fff; color: #222; font-family: sans-serif; line-height: 1.4;
           max-width: 50rem; margin: 2rem auto; padding: 0 1rem; }
    h2 { margin: 2rem 0 0; font-size: 1.2rem; }
    p { margin: 0.3rem 0 0.6rem; }
    pre { background: #f3f4f6; color: #222; border: 1px solid #d0d4da; border-radius: 4px;
          margin: 0; padding: 0.8rem; white-space: pre-wrap; overflow-wrap: anywhere; }
    a { color: #0b57d0; }
  CSS

  # Ein Abschnitt der Ergebnisseite, content wird als JSON angezeigt
  Section = Struct.new(:title, :description, :content)

  class RequestFailed < StandardError; end

  def initialize(provider)
    @provider = Rack::MockRequest.new(provider)
    # state => nonce und code_verifier der laufenden Logins
    @pending = {}
  end

  def call(env)
    request = Rack::Request.new(env)
    case request.path_info
    when '', '/' then start_login(request)
    when '/callback' then show_result(request)
    else [404, { 'content-type' => 'text/plain' }, ['Not Found']]
    end
  end

  private

  def start_login(request)
    state = SecureRandom.urlsafe_base64(16)
    login = { nonce: SecureRandom.urlsafe_base64(16), code_verifier: SecureRandom.urlsafe_base64(48) }
    @pending[state] = login

    query = {
      'client_id' => CLIENT_ID,
      'redirect_uri' => redirect_uri(request),
      'response_type' => 'code',
      'scope' => ALL_SCOPES,
      'state' => state,
      'nonce' => login[:nonce],
      'code_challenge' => Digest::SHA256.base64digest(login[:code_verifier]).tr('+/', '-_').delete('='),
      'code_challenge_method' => 'S256'
    }.merge(request.GET)
    [302, { 'location' => "#{discovery(request)['authorization_endpoint']}?#{Rack::Utils.build_query(query)}" }, []]
  rescue RequestFailed => e
    render_error('Die QEDDB hat eine Anfrage des Testclients abgelehnt.', e.message)
  end

  def show_result(request)
    login = @pending.delete(request.GET['state'])
    unless login
      return render_error('Zu diesem state läuft kein Login. Server neu gestartet oder Seite neu geladen?',
                          request.GET)
    end
    if request.GET.key?('error')
      return render_error('Die QEDDB hat statt eines Codes diesen Fehler zurückgegeben.', request.GET)
    end

    render_page('Login erfolgreich', redeem_code(request, login))
  rescue RequestFailed => e
    render_error('Die QEDDB hat eine Anfrage des Testclients abgelehnt.', e.message)
  rescue JWT::DecodeError => e
    render_error('Das ID-Token ist ungültig.', e.message)
  end

  def redeem_code(request, login)
    config = discovery(request)
    tokens = fetch(
      'POST', config['token_endpoint'],
      'HTTP_AUTHORIZATION' => "Basic #{["#{CLIENT_ID}:#{CLIENT_SECRET}"].pack('m0')}",
      params: { grant_type: 'authorization_code', code: request.GET['code'],
                redirect_uri: redirect_uri(request), code_verifier: login[:code_verifier] }
    )
    id_token = verify_id_token(tokens['id_token'], config)
    userinfo = fetch('GET', config['userinfo_endpoint'], 'HTTP_AUTHORIZATION' => "Bearer #{tokens['access_token']}")
    success_sections(id_token, userinfo, nonce_ok: id_token['nonce'] == login[:nonce])
  end

  def success_sections(id_token, userinfo, nonce_ok:)
    [
      Section.new('Prüfung', 'Signatur, Issuer, Audience und Ablaufzeit des ID-Tokens sind gültig. Die nonce muss ' \
                             'mit der aus der Anfrage übereinstimmen, sonst gehört das Token zu einem anderen Login.',
                  { nonce_ok: nonce_ok }),
      Section.new('ID-Token', 'Wer hat sich wann eingeloggt? Signiert von der QEDDB und direkt beim Einlösen des ' \
                              'Codes mitgeschickt. Welche Daten enthalten sind, hängt von den Scopes ab.', id_token),
      Section.new('Userinfo', 'Antwort von /oauth/userinfo, abgerufen mit dem Access Token. Enthält dieselben Daten ' \
                              'zur Person, für Anwendungen, die sie nicht aus dem ID-Token lesen.', userinfo)
    ]
  end

  # Prüft Signatur, Issuer, Audience und Ablaufzeit
  def verify_id_token(id_token, config)
    JWT.decode(
      id_token, nil, true,
      algorithms: config['id_token_signing_alg_values_supported'],
      jwks: JWT::JWK::Set.new(fetch('GET', config['jwks_uri'])),
      iss: config['issuer'], verify_iss: true,
      aud: CLIENT_ID, verify_aud: true
    ).first
  end

  def discovery(request)
    fetch('GET', "#{request.base_url}/.well-known/openid-configuration")
  end

  # Ruft die QEDDB direkt im selben Prozess auf. Über HTTP ginge es in Docker nur,
  # wenn der Port innen und außen gleich ist.
  def fetch(method, url, options = {})
    # MockRequest setzt keinen Host-Header, ohne den blockiert Rails die Anfrage
    response = @provider.request(method, url, 'HTTP_HOST' => URI(url).authority, **options)
    raise RequestFailed, "#{url}: #{response.status} #{response.body.truncate(500)}" unless response.successful?

    JSON.parse(response.body)
  end

  def redirect_uri(request)
    "#{request.base_url}#{request.script_name}/callback"
  end

  def render_error(description, content)
    render_page('Login fehlgeschlagen', [Section.new('Fehler', description, content)])
  end

  def render_page(title, sections)
    html = <<~HTML
      <!DOCTYPE html>
      <html lang="de">
      <head><meta charset="utf-8"><title>OIDC-Testclient</title><style>#{STYLE}</style></head>
      <body>
      <h1>#{escape(title)}</h1>
      #{sections.map { |section| render_section(section) }.join}
      <p><a href="/oidc_test">Nochmal einloggen</a></p>
      </body>
      </html>
    HTML
    [200, { 'content-type' => 'text/html; charset=utf-8' }, [html]]
  end

  def render_section(section)
    content = section.content
    content = JSON.pretty_generate(content) unless content.is_a?(String)
    "<h2>#{escape(section.title)}</h2><p>#{escape(section.description)}</p><pre>#{escape(content)}</pre>"
  end

  def escape(text)
    Rack::Utils.escape_html(text)
  end
end
