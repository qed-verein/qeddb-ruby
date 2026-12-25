# This file is used by Rack-based servers to start the application.

require_relative 'config/environment'

# Testclient für den Login per OpenID Connect
if Rails.env.development?
  require_relative 'dev/oidc_test_client'
  map('/oidc_test') { run OidcTestClient.new(Rails.application) }
end

run Rails.application
Rails.application.load_server
