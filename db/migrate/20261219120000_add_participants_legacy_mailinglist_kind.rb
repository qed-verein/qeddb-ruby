# Ältere Teili-Verteiler heißen noch "<veranstaltung>-teilnehmer" statt "<veranstaltung>-teilis".
# Diese sollen vom Mailinglisten-Skript anders behandelt werden.
class AddParticipantsLegacyMailinglistKind < ActiveRecord::Migration[6.1]
  # Stand der Enums zum Zeitpunkt dieser Migration. Bewusst nicht aus den Models gelesen,
  # damit spätere Änderungen an den Models diese Migration nicht verändern.
  OLD_KINDS = %w[manual function organizers participants exchange bulletin].freeze
  NEW_KINDS = (OLD_KINDS + %w[participants_legacy]).freeze

  LEGACY_SUFFIX = '-teilnehmer'.freeze

  def up
    change_column :mailinglists, :kind, enum_type(NEW_KINDS), default: 'manual', null: false

    execute <<~SQL.squish
      UPDATE mailinglists
      SET kind = 'participants_legacy'
      WHERE kind = 'participants'
        AND title LIKE #{connection.quote("%#{LEGACY_SUFFIX}")}
    SQL
  end

  def down
    execute <<~SQL.squish
      UPDATE mailinglists
      SET kind = 'participants'
      WHERE kind = 'participants_legacy'
    SQL

    change_column :mailinglists, :kind, enum_type(OLD_KINDS), default: 'manual', null: false
  end

  private

  # %w[a b] => "ENUM('a','b')"
  def enum_type(values)
    "ENUM(#{values.map { |v| connection.quote(v) }.join(',')})"
  end
end
