# Ein Authorization Code, den eine Anwendung gegen ein Access Token eintauscht
class OauthAccessGrant < ApplicationRecord
  include ::Doorkeeper::Orm::ActiveRecord::Mixins::AccessGrant
  include RequiresActiveOwner
end
