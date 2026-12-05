class AddFieldsToMailinglists < ActiveRecord::Migration[6.1]
  def change
    change_table :mailinglists, bulk: true do |t|
      t.integer :kind, default: 0, null: false
      t.string :sender_display_name
      t.references :event
    end

    up_only do
      # Backfill event_id from the old rule: a mailinglist counted as
      # event-related if its receiver_group belonged to an event.
      execute <<~SQL.squish
        UPDATE mailinglists
        INNER JOIN groups ON groups.id = mailinglists.receiver_group_id
        SET mailinglists.event_id = groups.event_id
        WHERE groups.event_id IS NOT NULL
      SQL

      # Backfill mailinglist type
      #   0 manual -> manual 0
      #   1 board_members -> function 3
      #   2 treasurers -> function 3
      #   3 admins -> function 3
      #   4 members -> bulletin 4
      #   5 externals -> bulletin 4
      #   6 newsletter_subscribers -> bulletin 4
      #   7 organizers -> organizers 1
      #   8 participants -> participants 2
      #   9 auditors -> function 3
      execute <<~SQL.squish
        UPDATE mailinglists
        INNER JOIN groups ON groups.id = mailinglists.receiver_group_id
        SET mailinglists.kind = CASE groups.kind
                                   WHEN 0 THEN 0
                                   WHEN 1 THEN 3
                                   WHEN 2 THEN 3
                                   WHEN 3 THEN 3
                                   WHEN 4 THEN 4
                                   WHEN 5 THEN 4
                                   WHEN 6 THEN 4
                                   WHEN 7 THEN 1
                                   WHEN 8 THEN 2
                                   WHEN 9 THEN 3
                                 END
      SQL
    end
  end
end
