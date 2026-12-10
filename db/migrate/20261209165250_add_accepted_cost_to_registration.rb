class AddAcceptedCostToRegistration < ActiveRecord::Migration[8.1]
  def change
    add_column :registrations, :accepted_cost, :decimal, precision: 10, scale: 2
    up_only do
      # Assume that everyone has accepted the actual cost of seminars so far
      execute <<~SQL.squish
        UPDATE registrations
        SET accepted_cost = (
          SELECT cost
          FROM events
          WHERE events.id = registrations.event_id
        )
      SQL
    end
  end
end
