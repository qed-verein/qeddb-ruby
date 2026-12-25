# Tabellen für Doorkeeper (OAuth2-/OpenID-Connect-Provider).
# Siehe config/initializers/doorkeeper.rb
class CreateDoorkeeperTables < ActiveRecord::Migration[8.1]
  def change
    # Anwendungen, die sich über die QEDDB einloggen dürfen
    create_table :oauth_applications do |t|
      t.string  :name,         null: false
      t.string  :uid,          null: false, index: { unique: true }
      # Nur als Hash gespeichert, siehe hash_application_secrets
      t.string  :secret,       null: false
      t.text    :redirect_uri, null: false
      t.string  :scopes,       null: false, default: ''
      t.boolean :confidential, null: false, default: true
      t.timestamps             null: false
    end

    # Kurzlebige Authorization Codes
    create_table :oauth_access_grants do |t|
      t.references :resource_owner, null: false, foreign_key: { to_table: :people, on_delete: :cascade }
      t.references :application,    null: false, foreign_key: { to_table: :oauth_applications, on_delete: :cascade }
      t.string   :token,        null: false, index: { unique: true }
      t.integer  :expires_in,   null: false
      t.text     :redirect_uri, null: false
      t.string   :scopes,       null: false, default: ''
      t.string   :code_challenge
      t.string   :code_challenge_method
      t.datetime :created_at, null: false
      t.datetime :revoked_at
    end

    # Access Tokens (Refresh Tokens sind deaktiviert, die Spalten braucht Doorkeeper aber trotzdem)
    create_table :oauth_access_tokens do |t|
      t.references :resource_owner, foreign_key: { to_table: :people, on_delete: :cascade }
      t.references :application,    null: false, foreign_key: { to_table: :oauth_applications, on_delete: :cascade }
      t.string   :token,         null: false, index: { unique: true }
      t.string   :refresh_token, index: { unique: true }
      t.integer  :expires_in
      t.string   :scopes
      t.datetime :created_at, null: false
      t.datetime :revoked_at
      t.string   :previous_refresh_token, null: false, default: ''
    end
  end
end
