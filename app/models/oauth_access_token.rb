# Ein Access Token, mit dem eine Anwendung /oauth/userinfo abfragen kann
class OauthAccessToken < ApplicationRecord
  include ::Doorkeeper::Orm::ActiveRecord::Mixins::AccessToken
  include RequiresActiveOwner
end
