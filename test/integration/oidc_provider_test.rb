require 'test_helper'

# Login anderer Anwendungen über die QEDDB per OpenID Connect
# (config/initializers/doorkeeper.rb und doorkeeper_openid_connect.rb)
class OidcProviderTest < ActionDispatch::IntegrationTest
  REDIRECT_URI = 'https://wiki.qed-verein.de/oidc/callback'.freeze
  ALL_SCOPES = 'openid profile email membership groups events'.freeze

  setup do
    # Wie in default_url_options, sonst sind Redirects mit *_url (z.B. beim Logout) "fremde" Hosts
    host! 'localhost:3000'
    @client = OauthApplication.create!(
      name: 'Wiki', redirect_uri: REDIRECT_URI, scopes: ALL_SCOPES, confidential: true
    )
    # Wird nur gehasht gespeichert und ist nur direkt nach dem Anlegen verfügbar
    @client_secret = @client.plaintext_secret
    @person = people(:testmitglied)
    @code_verifier = SecureRandom.urlsafe_base64(48)
  end

  test 'discovery document advertises only the hardened configuration' do
    get '/.well-known/openid-configuration'

    assert_response :success
    config = response.parsed_body

    assert_equal Rails.application.config.oidc_issuer, config['issuer']
    assert_equal %w[code], config['response_types_supported']
    assert_equal %w[authorization_code], config['grant_types_supported']
    assert_equal %w[S256], config['code_challenge_methods_supported']
    assert_equal ALL_SCOPES.split, config['scopes_supported']
  end

  test 'complete authorization code flow with id token and userinfo' do
    get '/oauth/authorize', params: authorize_params(nonce: 'n-0S6_WzA2Mj')

    assert_redirected_to login_path

    login(@person)
    events = @person.participated_events.sort_by(&:start).map { |ev| { 'id' => ev.id, 'title' => ev.title } }

    assert_redirected_to %r{/oauth/authorize\?}
    follow_redirect!

    tokens = exchange_code(code_from_redirect)
    claims = decode_id_token(tokens['id_token'])

    assert_equal Rails.application.config.oidc_issuer, claims['iss']
    assert_equal @client.uid, claims['aud']
    assert_equal @person.id.to_s, claims['sub']
    assert_equal 'n-0S6_WzA2Mj', claims['nonce']
    assert_equal 'Testmitglied', claims['preferred_username']
    assert_equal 'Tim Geidl', claims['name']
    assert claims['qed_member']
    assert_equal %w[members], claims['groups']
    assert_predicate @person.participated_events, :exists?
    assert_equal events, claims['events']

    get '/oauth/userinfo', headers: { 'Authorization' => "Bearer #{tokens['access_token']}" }

    assert_response :success
    userinfo = response.parsed_body

    assert_equal @person.id.to_s, userinfo['sub']
    assert_equal 'Testmitglied', userinfo['preferred_username']
    assert userinfo['qed_member']
    assert_equal %w[members], userinfo['groups']
    assert_equal events, userinfo['events']
  end

  test 'non-members get their pending and confirmed events' do
    person = people(:person1)
    person.update_columns(member_until: 1.day.ago) # rubocop:disable Rails/SkipsModelValidations
    login(person)
    get '/oauth/authorize', params: authorize_params
    claims = decode_id_token(exchange_code(code_from_redirect)['id_token'])

    assert_not claims['qed_member']
    assert_equal %w[externals], claims['groups']
    # Ausstehend bei der Mathematikkonferenz zählt, abgelehnt bei der Physikerkonferenz nicht
    event = events(:event_mathematikkonferenz)

    assert_equal [{ 'id' => event.id, 'title' => 'Mathematikkonferenz 2002' }], claims['events']
  end

  test 'the id token contains the time of the login, not of the token' do
    freeze_time
    login(@person)
    login_time = Time.current.to_i
    travel 10.minutes
    get '/oauth/authorize', params: authorize_params(max_age: 3600)
    claims = decode_id_token(exchange_code(code_from_redirect)['id_token'])

    assert_equal login_time, claims['auth_time']
    assert_equal login_time + 10.minutes.to_i, claims['iat']
  end

  test 'the time of the login cannot be forged with a parameter' do
    freeze_time
    login(@person)
    get '/oauth/authorize', params: authorize_params(auth_time: 1.day.from_now.to_i)
    claims = decode_id_token(exchange_code(code_from_redirect)['id_token'])

    assert_equal Time.current.to_i, claims['auth_time']
  end

  test 'each scope sends exactly its claims' do
    standard_claims = %w[iss sub aud exp iat nonce auth_time]
    {
      'openid' => [],
      'openid profile' => %w[preferred_username name],
      'openid membership' => %w[qed_member],
      'openid email' => %w[email],
      'openid groups' => %w[groups],
      'openid events' => %w[events]
    }.each do |scope, expected|
      login(@person)
      get '/oauth/authorize', params: authorize_params(scope: scope)
      claims = decode_id_token(exchange_code(code_from_redirect)['id_token'])

      assert_equal expected.sort, (claims.keys - standard_claims).sort, "Claims for scope '#{scope}'"
      delete logout_path
    end
  end

  test 'the groups claim contains fixed roles instead of group titles' do
    {
      admin: %w[admins members],
      testvorstand: %w[board_members members],
      testkassier: %w[board_members members],
      testmitglied: %w[members],
      testextern: %w[externals]
    }.each do |fixture, expected|
      login(people(fixture))
      get '/oauth/authorize', params: authorize_params(scope: 'openid groups')
      claims = decode_id_token(exchange_code(code_from_redirect)['id_token'])

      assert_equal expected, claims['groups'], "Groups of #{fixture}"
      delete logout_path
    end
  end

  test 'the email claim is a unique placeholder and never the real address' do
    [@person, people(:testvorstand)].each do |person|
      person.update_columns(email_address: 'shared@example.com') # rubocop:disable Rails/SkipsModelValidations
      login(person)
      get '/oauth/authorize', params: authorize_params(scope: 'openid email')
      tokens = exchange_code(code_from_redirect)
      claims = decode_id_token(tokens['id_token'])
      get '/oauth/userinfo', headers: { 'Authorization' => "Bearer #{tokens['access_token']}" }

      assert_equal "person-#{person.id}@qed.oidc.invalid", claims['email']
      assert_equal claims['email'], response.parsed_body['email']
      delete logout_path
    end
  end

  test 'scopes we do not offer are refused' do
    login(@person)
    get '/oauth/authorize', params: authorize_params(scope: 'openid phone')

    assert_redirected_to(/error=invalid_scope/)
  end

  test 'a logged-in person is sent straight back without login form or consent screen' do
    login(@person)
    get '/oauth/authorize', params: authorize_params

    assert_redirected_to(/\A#{Regexp.escape(REDIRECT_URI)}\?code=/)
  end

  test 'clients cannot request scopes they are not registered for' do
    @client.update!(scopes: 'openid profile')
    login(@person)
    get '/oauth/authorize', params: authorize_params(scope: 'openid groups')

    assert_redirected_to(/error=invalid_scope/)
  end

  test 'authorization codes need the right PKCE verifier and work only once' do
    login(@person)
    get '/oauth/authorize', params: authorize_params
    code = code_from_redirect

    post '/oauth/token', params: token_params(code).merge(code_verifier: 'wrong' * 10), headers: client_auth

    assert_response :bad_request

    get '/oauth/authorize', params: authorize_params
    code = code_from_redirect
    exchange_code(code)
    post '/oauth/token', params: token_params(code), headers: client_auth

    assert_response :bad_request
  end

  test 'the client secret is required' do
    login(@person)
    get '/oauth/authorize', params: authorize_params
    post '/oauth/token', params: token_params(code_from_redirect),
                         headers: client_auth(secret: 'not-the-secret')

    assert_response :unauthorized
  end

  test 'deactivated people are logged out instead of getting tokens' do
    login(@person)
    @person.update_columns(active: false) # rubocop:disable Rails/SkipsModelValidations
    get '/oauth/authorize', params: authorize_params

    assert_redirected_to login_path

    login(@person)
    get '/oauth/authorize', params: authorize_params

    assert_redirected_to login_path
  end

  test 'access tokens of deactivated people are refused' do
    login(@person)
    get '/oauth/authorize', params: authorize_params
    access_token = exchange_code(code_from_redirect)['access_token']
    @person.update_columns(active: false) # rubocop:disable Rails/SkipsModelValidations

    get '/oauth/userinfo', headers: { 'Authorization' => "Bearer #{access_token}" }

    assert_response :unauthorized
    assert_includes response.headers['WWW-Authenticate'], 'invalid_token'

    post '/oauth/introspect', params: { token: access_token }, headers: client_auth

    assert_response :success
    assert_equal({ 'active' => false }, response.parsed_body)
  end

  test 'codes of deactivated people cannot be exchanged' do
    login(@person)
    get '/oauth/authorize', params: authorize_params
    code = code_from_redirect
    @person.update_columns(active: false) # rubocop:disable Rails/SkipsModelValidations

    assert_no_difference -> { OauthAccessToken.count } do
      post '/oauth/token', params: token_params(code), headers: client_auth
    end

    assert_response :bad_request
    assert_equal 'invalid_grant', response.parsed_body['error']
  end

  test 'prompt=none without a session returns login_required instead of showing a form' do
    get '/oauth/authorize', params: authorize_params(prompt: 'none')

    assert_redirected_to(/error=login_required/)
  end

  test 'prompt=login asks for the password again' do
    login(@person)
    get '/oauth/authorize', params: authorize_params(prompt: 'login')

    assert_redirected_to login_path
    login(@person)

    assert_redirected_to %r{/oauth/authorize\?}
    assert_not_includes response.location, 'prompt'
  end

  test 'prompt=login asks for the password only once when logged out' do
    get '/oauth/authorize', params: authorize_params(prompt: 'login')

    assert_redirected_to login_path
    login(@person)
    follow_redirect!

    assert_predicate code_from_redirect, :present?
  end

  test 'prompt=none does not change where the next login leads' do
    get '/oauth/authorize', params: authorize_params(prompt: 'none')

    assert_redirected_to(/error=login_required/)
    assert_nil flash[:notice]
    login(@person)

    assert_redirected_to root_path
  end

  test 'requests that fail immediately do not change where the next login leads' do
    {
      'select_account' => 'account_selection_required',
      'consent select_account' => 'account_selection_required',
      'unknown' => 'invalid_request'
    }.each do |prompt, error|
      get '/oauth/authorize', params: authorize_params(prompt: prompt)

      assert_redirected_to(/error=#{error}/)
      assert_nil flash[:notice]
      login(@person)

      assert_redirected_to root_path, "prompt=#{prompt}"
      reset!
      host! 'localhost:3000'
    end
  end

  test 'requests that cannot succeed do not log people out' do
    login(@person)
    get '/oauth/authorize', params: authorize_params(prompt: 'login select_account')

    assert_redirected_to(/error=login_required/)

    get person_path(@person)

    assert_response :success
  end

  test 'prompt=consent shows a form that keeps all parameters including the nonce' do
    get '/oauth/authorize', params: authorize_params(prompt: 'consent', nonce: 'n-0S6_WzA2Mj')

    assert_redirected_to login_path
    login(@person)
    follow_redirect!

    assert_response :success
    # Abschicken wie im Browser, mit genau den Feldern des Formulars
    forms = css_select('form[action="/oauth/authorize"]').map do |form|
      form.css('input[type=hidden]').to_h { |input| [input['name'], input['value']] }
    end

    assert_equal(%w[n-0S6_WzA2Mj] * 2, forms.pluck('nonce'))
    approve = forms.find { |fields| fields['_method'].nil? }
    post '/oauth/authorize', params: approve
    claims = decode_id_token(exchange_code(code_from_redirect)['id_token'])

    assert_equal 'n-0S6_WzA2Mj', claims['nonce']
  end

  test 'the longest return URL fits into the session cookie, longer ones are dropped' do
    get '/oauth/authorize', params: authorize_params(state: '')
    padding = OidcReturnUrl::MAX_BYTES - session[:return_to_url].bytesize
    reset!
    host! 'localhost:3000'

    get '/oauth/authorize', params: authorize_params(state: 'x' * padding)

    assert_redirected_to login_path
    assert_equal OidcReturnUrl::MAX_BYTES, session[:return_to_url].bytesize
    # Auch mit fehlgeschlagenem Login muss die Session noch ins Cookie passen
    post login_path, params: { account_name: @person.account_name, password: 'wrong' }

    assert_response :success
    login(@person)

    assert_redirected_to %r{/oauth/authorize\?}
    reset!
    host! 'localhost:3000'

    [padding + 1, 5000].each do |length|
      get '/oauth/authorize', params: authorize_params(state: 'x' * length)

      assert_redirected_to login_path
      assert_nil session[:return_to_url]
    end
    login(@person)

    assert_redirected_to root_path
  end

  test 'max_age asks for the password only once, even on slow connections' do
    freeze_time
    login(@person)
    travel 5.seconds

    # Erst eingeloggt mit zu altem Login, dann ausgeloggt
    2.times do
      get '/oauth/authorize', params: authorize_params(max_age: 0)

      assert_redirected_to login_path
      login(@person)
      login_time = Time.current.to_i
      travel 3.seconds
      follow_redirect!
      claims = decode_id_token(exchange_code(code_from_redirect)['id_token'])

      assert_equal login_time, claims['auth_time']
      delete logout_path
    end
  end

  test 'redirect URIs must stay on our domain and use https' do
    [
      'https://evil.example.com/callback',
      'https://qed-verein.de.evil.example.com/callback',
      'https://evilqed-verein.de/callback',
      'http://wiki.qed-verein.de/callback',
      'ftp://wiki.qed-verein.de/callback',
      'myapp://wiki.qed-verein.de/callback',
      'myapp://localhost/callback',
      # Out-of-Band, auch versteckt als zweite URI
      'urn:ietf:wg:oauth:2.0:oob',
      'urn:ietf:wg:oauth:2.0:oob:auto',
      "https://wiki.qed-verein.de/callback\nurn:ietf:wg:oauth:2.0:oob"
    ].each do |uri|
      client = OauthApplication.new(name: 'Evil', redirect_uri: uri, scopes: 'openid')

      assert_not client.valid?, "#{uri} must be rejected"
    end

    %w[https://qed-verein.de/callback https://gallery.qed-verein.de/callback].each do |uri|
      assert OauthApplication.new(name: 'Good', redirect_uri: uri, scopes: 'openid').valid?, "#{uri} must be accepted"
    end
  end

  test 'only confidential clients can be created' do
    assert_not OauthApplication.new(name: 'SPA', redirect_uri: REDIRECT_URI, confidential: false,
                                    scopes: 'openid').valid?

    login(people(:admin))
    post '/admin/privileged_mode'

    assert_no_difference -> { OauthApplication.count } do
      post '/oauth/applications', params: {
        doorkeeper_application: { name: 'SPA', redirect_uri: REDIRECT_URI, scopes: 'openid', confidential: '0' }
      }
    end
    assert_includes response.body, 'Öffentliche Clients (ohne Client Secret) sind nicht erlaubt'

    assert_difference -> { OauthApplication.count } do
      post '/oauth/applications', params: {
        doorkeeper_application: { name: 'Chat', redirect_uri: REDIRECT_URI, scopes: 'openid', confidential: '1' }
      }
    end
  end

  test 'only clients with scopes can be created' do
    assert_not OauthApplication.new(name: 'SPA', redirect_uri: REDIRECT_URI, confidential: true, scopes: '').valid?
    assert_not OauthApplication.new(name: 'SPA', redirect_uri: REDIRECT_URI, confidential: true, scopes: nil).valid?
    assert_not OauthApplication.new(name: 'SPA', redirect_uri: REDIRECT_URI, confidential: true,
                                    scopes: '           ').valid?

    login(people(:admin))
    post '/admin/privileged_mode'

    ['', nil, '     '].each do |scopes|
      assert_no_difference -> { OauthApplication.count } do
        post '/oauth/applications', params: {
          doorkeeper_application: { name: 'SPA', redirect_uri: REDIRECT_URI, scopes: scopes, confidential: '1' }
        }
      end
      assert_includes response.body, 'Muss ausgefüllt werden'
    end

    assert_difference -> { OauthApplication.count } do
      post '/oauth/applications', params: {
        doorkeeper_application: { name: 'Chat', redirect_uri: REDIRECT_URI, scopes: 'openid', confidential: '1' }
      }
    end
  end

  test 'only clients with the scope openid can be created' do
    client = OauthApplication.new(name: 'Chat', redirect_uri: REDIRECT_URI, scopes: 'profile groups')

    assert_not client.valid?
    assert client.errors.of_kind?(:scopes, :openid_missing)
  end

  test 'requests without the scope openid give no access to data and still respect prompt' do
    login(@person)
    get '/oauth/authorize', params: authorize_params(scope: 'profile')
    tokens = exchange_code(code_from_redirect)

    assert_not_includes tokens.keys, 'id_token'

    get '/oauth/userinfo', headers: { 'Authorization' => "Bearer #{tokens['access_token']}" }

    assert_response :forbidden

    get '/oauth/authorize', params: authorize_params(scope: 'profile', prompt: 'login')

    assert_redirected_to login_path
  end

  test 'the test client from the fixtures is valid and has the documented secret' do
    client = oauth_applications(:testclient)

    assert_predicate client, :valid?
    assert_equal client, OauthApplication.by_uid_and_secret('testclient', 'testsecret')
    assert_nil OauthApplication.by_uid_and_secret('testclient', 'wrong')
  end

  test 'Doorkeeper uses our classes' do
    assert_equal OauthApplication, Doorkeeper.config.application_model
    assert_equal OauthAccessGrant, Doorkeeper.config.access_grant_model
    assert_equal OauthAccessToken, Doorkeeper.config.access_token_model
  end

  test 'the page for out-of-band codes is gone' do
    login(@person)
    get '/oauth/authorize/native', params: { code: 'Bitte an +49 123 456 schicken' }

    assert_response :not_found
    assert_not_includes response.body, 'Bitte'
  end

  test 'the unused token info endpoint is gone' do
    get '/oauth/token/info'

    assert_response :not_found
  end

  # Doorkeeper hält Out-of-Band-URIs zwar immer für gültig, verlangt aber, dass
  # sie beim Client gespeichert sind. Das verhindert OauthApplication.
  test 'clients cannot request an out-of-band redirect they are not registered for' do
    login(@person)

    %w[urn:ietf:wg:oauth:2.0:oob urn:ietf:wg:oauth:2.0:oob:auto].each do |uri|
      assert_no_difference -> { OauthAccessGrant.count } do
        get '/oauth/authorize', params: authorize_params(redirect_uri: uri)
      end

      assert_response :bad_request, "#{uri} must be refused"
      assert_nil response.location
    end
  end

  test 'the code exchange must use the same redirect URI, not an out-of-band one' do
    login(@person)
    get '/oauth/authorize', params: authorize_params
    code = code_from_redirect

    post '/oauth/token', params: token_params(code).merge(redirect_uri: 'urn:ietf:wg:oauth:2.0:oob'),
                         headers: client_auth

    assert_response :bad_request
    assert_equal 'invalid_grant', response.parsed_body['error']
  end

  test 'only admins in privileged mode can manage clients' do
    login(@person)
    get '/oauth/applications'

    assert_redirected_to root_path
    assert_equal I18n.t('sessions.access_denied'), flash[:alert]

    delete logout_path
    login(people(:admin))
    get '/oauth/applications'

    assert_redirected_to root_path
    assert_equal I18n.t('sessions.access_denied'), flash[:alert]

    post '/admin/privileged_mode'
    get '/oauth/applications'

    assert_response :success
  end

  test 'the menu links to client management only for admins in privileged mode' do
    login(people(:admin))
    get root_path

    assert_select '#mainnav a[href=?]', oauth_applications_path, count: 0

    post '/admin/privileged_mode'
    get root_path

    assert_select '#mainnav a[href=?]', oauth_applications_path, text: 'Anwendungen'
  end

  private

  def login(person)
    post login_path, params: { account_name: person.account_name, password: 'mypassword' }
  end

  def authorize_params(**overrides)
    {
      client_id: @client.uid, redirect_uri: REDIRECT_URI, response_type: 'code',
      scope: ALL_SCOPES, state: 'xyz',
      code_challenge: Base64.urlsafe_encode64(Digest::SHA256.digest(@code_verifier), padding: false),
      code_challenge_method: 'S256'
    }.merge(overrides)
  end

  def code_from_redirect
    assert_response :redirect
    location = URI.parse(response.location)

    assert_equal REDIRECT_URI, "#{location.scheme}://#{location.host}#{location.path}"
    query = Rack::Utils.parse_query(location.query)

    assert_equal 'xyz', query['state']
    query.fetch('code')
  end

  def token_params(code)
    { grant_type: 'authorization_code', code: code, redirect_uri: REDIRECT_URI, code_verifier: @code_verifier }
  end

  def client_auth(secret: @client_secret)
    { 'Authorization' => ActionController::HttpAuthentication::Basic.encode_credentials(@client.uid, secret) }
  end

  def exchange_code(code)
    post '/oauth/token', params: token_params(code), headers: client_auth

    assert_response :success
    response.parsed_body
  end

  def decode_id_token(id_token)
    get '/oauth/discovery/keys'
    jwks = JWT::JWK::Set.new(response.parsed_body)
    JWT.decode(id_token, nil, true, algorithms: ['RS256'], jwks: jwks,
                                    iss: Rails.application.config.oidc_issuer, verify_iss: true,
                                    aud: @client.uid, verify_aud: true).first
  end
end
