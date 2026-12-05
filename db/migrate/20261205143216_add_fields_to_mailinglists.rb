class AddFieldsToMailinglists < ActiveRecord::Migration[6.1]
  # Stand der Enums zum Zeitpunkt dieser Migration. Bewusst nicht aus den Models gelesen,
  # damit spätere Änderungen an den Models diese Migration nicht verändern.
  MAILINGLIST_KINDS = %w[manual function organizers participants exchange bulletin].freeze
  MODERATION_STATES = %w[never always unknown_senders].freeze

  # groups.kind bleibt eine Integer-Spalte
  GROUP_KINDS = {
    manual: 0, board_members: 1, treasurers: 2, admins: 3, members: 4,
    externals: 5, newsletter_subscribers: 6, organizers: 7, participants: 8, auditors: 9
  }.freeze

  # Art der Empfängergruppe => Art und Moderationsstatus der Mailingliste
  # rubocop:disable Layout/HashAlignment -- als Tabelle ausgerichtet
  BACKFILL = {
    manual:                 { kind: 'manual',       moderation_state: 'unknown_senders' },
    board_members:          { kind: 'function',     moderation_state: 'never' },
    treasurers:             { kind: 'function',     moderation_state: 'never' },
    admins:                 { kind: 'function',     moderation_state: 'never' },
    members:                { kind: 'bulletin',     moderation_state: 'unknown_senders' },
    externals:              { kind: 'bulletin',     moderation_state: 'always' },
    newsletter_subscribers: { kind: 'bulletin',     moderation_state: 'always' },
    organizers:             { kind: 'organizers',   moderation_state: 'never' },
    participants:           { kind: 'participants', moderation_state: 'unknown_senders' },
    auditors:               { kind: 'function',     moderation_state: 'never' }
  }.freeze
  # rubocop:enable Layout/HashAlignment

  def change
    change_table :mailinglists, bulk: true do |t|
      t.column :kind, enum_type(MAILINGLIST_KINDS), default: 'manual', null: false
      t.column :moderation_state, enum_type(MODERATION_STATES), default: 'unknown_senders', null: false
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

      # Backfill kind and moderation_state from the kind of the receiver group (see BACKFILL)
      execute <<~SQL.squish
        UPDATE mailinglists
        INNER JOIN groups ON groups.id = mailinglists.receiver_group_id
        SET mailinglists.kind             = #{case_for(:kind, MAILINGLIST_KINDS)},
            mailinglists.moderation_state = #{case_for(:moderation_state, MODERATION_STATES)}
      SQL
    end
  end

  private

  # %w[a b] => "ENUM('a','b')"
  def enum_type(values)
    "ENUM(#{values.map { |v| connection.quote(v) }.join(',')})"
  end

  # Builds "CASE groups.kind WHEN 1 THEN 'function' … END" from BACKFILL
  def case_for(attribute, allowed_values)
    whens = BACKFILL.map do |group_kind, targets|
      value = targets.fetch(attribute)
      raise ArgumentError, "Unknown #{attribute}: #{value}" unless allowed_values.include?(value)

      "WHEN #{GROUP_KINDS.fetch(group_kind)} THEN #{connection.quote(value)}"
    end
    "CASE groups.kind #{whens.join(' ')} END"
  end
end
