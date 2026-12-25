# Zeitpunkt des Logins (Unix-Zeit) für den Claim auth_time im ID-Token.
class AddAuthTimeToDoorkeeperTables < ActiveRecord::Migration[8.1]
  def change
    add_column :oauth_access_grants, :auth_time, :bigint
    add_column :oauth_access_tokens, :auth_time, :bigint
  end
end
