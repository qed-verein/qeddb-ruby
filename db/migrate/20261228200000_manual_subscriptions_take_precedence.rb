# Bisher war nicht festgelegt, ob in all_subscriptions der manuelle oder der automatische Eintrag gewinnt.
# Die neue View bevorzugt immer den manuellen. Davon darf es pro Verteiler und Adresse nur einen geben.
class ManualSubscriptionsTakePrecedence < ActiveRecord::Migration[6.1]
  def up
    abort_on_duplicates

    add_index :subscriptions, [:mailinglist_id, :email_address], unique: true
    update_view :all_subscriptions, version: 2
  end

  def down
    update_view :all_subscriptions, version: 1
    remove_index :subscriptions, [:mailinglist_id, :email_address]
  end

  private

  # Welcher Eintrag der richtige ist, können wir hier nicht entscheiden. Das muss jemand von Hand machen.
  def abort_on_duplicates
    duplicates = select_rows(<<~SQL.squish)
      SELECT mailinglist_id, MIN(email_address), GROUP_CONCAT(id ORDER BY id)
      FROM subscriptions
      WHERE mailinglist_id IS NOT NULL AND email_address IS NOT NULL
      GROUP BY mailinglist_id, email_address
      HAVING COUNT(*) > 1
    SQL
    return if duplicates.empty?

    list = duplicates.map { |mailinglist, address, ids| "Verteiler #{mailinglist}, #{address}: Einträge #{ids}" }
    raise "Doppelte Einträge in subscriptions, bitte zuerst bereinigen:\n#{list.join("\n")}"
  end
end
