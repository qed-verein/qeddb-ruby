class CreateUnsubscribeTokens < ActiveRecord::Migration[8.1]
  def change
    create_table :unsubscribe_tokens, id: :string, primary_key: :token_digest do |t|
      t.string :address, null: false
      t.datetime :expires, null: false
      t.references :mailinglist, null: false, foreign_key: true

      t.timestamps
    end
  end
end
