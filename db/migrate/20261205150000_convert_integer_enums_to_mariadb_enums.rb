# Stellt alle Enums, die bisher als Zahl gespeichert wurden, auf MariaDB-ENUM-Spalten um,
# die den Namen speichern. Passt außerdem die View recursive_members (über die z.B. die
# Gallery ihre Accounts bekommt) und die gespeicherten PaperTrail-Versionen an.
class ConvertIntegerEnumsToMariadbEnums < ActiveRecord::Migration[6.1]
  # Stand der Enums zum Zeitpunkt dieser Migration: alte Zahl => Name.
  # Bewusst nicht aus den Models gelesen, damit spätere Änderungen diese Migration nicht verändern.
  #
  # Die ENUM-Werte werden in der alten Reihenfolge angelegt. Da MariaDB bei Vergleichen mit Zahlen
  # den Index (ab 1) nimmt, funktionieren alte Abfragen wie "status IN (1, 2)" weiter.
  # Ausnahme: groups.kind beginnt bei 0, dort liegt jeder Index um eins daneben.
  ENUMS = [
    { table: :groups, column: :kind, item_type: 'Group', null: false,
      values: { 0 => 'manual', 1 => 'board_members', 2 => 'treasurers', 3 => 'admins', 4 => 'members',
                5 => 'externals', 6 => 'newsletter_subscribers', 7 => 'organizers', 8 => 'participants',
                9 => 'auditors' } },
    { table: :people, column: :gender, item_type: 'Person',
      values: { 1 => 'male', 2 => 'female', 3 => 'diverse' } },
    { table: :registrations, column: :status, item_type: 'Registration',
      values: { 1 => 'pending', 2 => 'confirmed', 3 => 'rejected', 4 => 'cancelled', 5 => 'dummy' } },
    { table: :payments, column: :payment_type, item_type: 'Payment',
      values: { 1 => 'regular_member', 2 => 'sponsor_member', 3 => 'donation', 4 => 'other', 5 => 'free_member',
                6 => 'sponsor_and_member' } },
    { table: :registration_payments, column: :payment_type, item_type: 'RegistrationPayment', old_default: 0,
      values: { 1 => 'transfer', 2 => 'expense' } },
    { table: :sepa_mandates, column: :sequence_type, item_type: 'SepaMandate',
      values: { 1 => 'first_use', 2 => 'recurring_use' } }
  ].freeze

  # Nur für diese Migration, unabhängig vom PaperTrail-Model
  class MigrationVersion < ActiveRecord::Base
    self.table_name = 'versions'
  end

  def up
    # MariaDB kann DDL nicht zurückrollen, daher alles prüfen, bevor die erste Spalte geändert wird
    assert_only_known_values!

    ENUMS.each do |enum|
      convert_column(enum, enum[:values], enum_type(enum[:values].values), default: nil)
      convert_versions(enum) { |value| enum[:values][Integer(value)] if value.match?(/\A\d+\z/) }
    end

    update_view :recursive_members, version: 4, revert_to_version: 3
  end

  def down
    update_view :recursive_members, version: 3, revert_to_version: 4

    ENUMS.each do |enum|
      numbers = enum[:values].invert
      convert_column(enum, numbers, :integer, default: enum[:old_default])
      convert_versions(enum) { |value| numbers[value.delete('"')]&.to_s if value.start_with?('"') }
    end
  end

  private

  # %w[a b] => "ENUM('a','b')"
  def enum_type(values)
    "ENUM(#{values.map { |v| connection.quote(v) }.join(',')})"
  end

  def assert_only_known_values!
    errors = ENUMS.filter_map do |enum|
      table, column = enum.values_at(:table, :column)
      unknown = connection.select_values(<<~SQL.squish)
        SELECT DISTINCT #{connection.quote_column_name(column)} FROM #{connection.quote_table_name(table)}
        WHERE #{connection.quote_column_name(column)} IS NOT NULL
          AND #{connection.quote_column_name(column)} NOT IN (#{enum[:values].keys.join(', ')})
      SQL
      "#{table}.#{column}: #{unknown.inspect}" if unknown.any?
    end
    return if errors.empty?

    raise ActiveRecord::MigrationError, "Unbekannte Enum-Werte, bitte vorher bereinigen: #{errors.join('; ')}"
  end

  # Wandelt die Spalte über einen Zwischenschritt als VARCHAR um:
  # 2 -> '2' -> 'confirmed' -> ENUM (bzw. rückwärts). Position, Indizes usw. der Spalte bleiben erhalten.
  def convert_column(enum, mapping, new_type, default:)
    table, column = enum.values_at(:table, :column)
    null = enum.fetch(:null, true)

    change_column table, column, :string, null: null, default: nil
    whens = mapping.map { |from, to| "WHEN #{connection.quote(from.to_s)} THEN #{connection.quote(to.to_s)}" }
    execute <<~SQL.squish
      UPDATE #{connection.quote_table_name(table)}
      SET #{connection.quote_column_name(column)} = CASE #{connection.quote_column_name(column)} #{whens.join(' ')} END
      WHERE #{connection.quote_column_name(column)} IS NOT NULL
    SQL
    change_column table, column, new_type, null: null, default: default
  end

  # PaperTrail speichert in versions.object (JSON) den Datenbankwert, also bisher die Zahl,
  # z.B. {"id":1,"status":2,...}. Ohne Anpassung würden alte Versionen den Wert verlieren.
  # Ersetzt wird nur der Wert dieses einen Schlüssels, der Rest des JSON bleibt unverändert.
  def convert_versions(enum)
    key = %("#{enum[:column]}":)
    pattern = /#{Regexp.escape(key)}("[^"]*"|\d+)(?=[,}])/

    versions = MigrationVersion.where(item_type: enum[:item_type]).where('object LIKE ?', "%#{key}%")
    versions.select(:id, :object).find_each do |version|
      object = version.object.sub(pattern) do |original|
        replacement = yield(Regexp.last_match(1))
        next original if replacement.nil?

        key + (replacement.match?(/\A\d+\z/) ? replacement : replacement.to_json)
      end
      version.update_column(:object, object) if object != version.object # rubocop:disable Rails/SkipsModelValidations
    end
  end
end
