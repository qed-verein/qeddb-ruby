# Die Klasse "PersonVcard" erzeugt eine vCard 3.0 (RFC 2426) einer Person.
# Enthalten ist, was show.html.erb dem aktuellen Benutzer anzeigt,
# außer den zusätzlichen Angaben (Bahnhof, Essenswünsche, Kommentar).
class PersonVcard
  MIME_TYPE = 'text/vcard'.freeze

  # aus RFC 2426
  MAX_LINE_BYTES = 75

  def initialize(person, policy)
    @person = person
    @policy = policy
  end

  def to_s
    lines = ['BEGIN:VCARD', 'VERSION:3.0']
    lines << "N:#{text(@person.last_name)};#{text(@person.first_name)};;;"
    lines << "FN:#{text(@person.full_name)}"
    lines << "UID:#{uid}"

    lines << "REV:#{Time.current.utc.strftime('%Y-%m-%dT%H:%M:%SZ')}"

    if @policy.show_email? && @person.email_address.present?
      lines << "EMAIL;TYPE=INTERNET,PREF:#{text(@person.email_address)}"
    end
    lines << "BDAY:#{@person.birthday.iso8601}" if @policy.show_birthday? && @person.birthday

    lines.concat(address_lines) if @policy.view_addresses?
    lines.concat(contact_lines) if @policy.view_contacts?

    lines << 'END:VCARD'
    lines.map { |line| fold(line) }.join("\r\n") << "\r\n"
  end

  def filename
    "#{@person.full_name}.vcf".gsub(%r{[[:cntrl:]/\\:*?"<>|]}, '_')
  end

  def uid
    "urn:uuid:#{Digest::UUID.uuid_v5(Rails.configuration.vcard_uid_namespace, "qeddb-person-#{@person.id}")}"
  end

  private

  def address_lines
    @person.addresses.map do |address|
      street = [address.street_name, address.house_number, address.address_addition].compact.join(' ')
      # Postfach;Adresszusatz;Straße;Ort;Region;PLZ;Land
      parts = ['', '', street, address.city, '', address.postal_code, address.country]
      "ADR:#{parts.map { |part| text(part) }.join(';')}"
    end
  end

  def contact_lines
    lines = []
    notes = []
    @person.contacts.each do |contact|
      if contact.phone?
        lines << "TEL;TYPE=#{contact.mobile? ? 'CELL' : 'VOICE'}:#{text(contact.identifier)}"
        next
      end

      case contact.protocol_key
      when 'email' then lines << "EMAIL;TYPE=INTERNET:#{text(contact.identifier)}"
      when 'jabber', 'xmpp' then lines << "IMPP:xmpp:#{uri(contact.identifier)}"
      when 'telegram' then lines << "URL:https://t.me/#{ERB::Util.url_encode(contact.identifier.to_s.strip)}"
      else notes << "#{contact.protocol.to_s.squish}: #{contact.identifier.to_s.squish}"
      end
    end
    lines << "NOTE:#{text(notes.join("\n"), multiline: true)}" if notes.any?
    lines
  end

  # TEXT-Werte nach RFC 2426 escapen, sodass Benutzereingaben keine zusätzlichen
  # vCard-Felder einschleusen können. Einzeilige Werte (Name, Telefon, ...) werden
  # zusammengezogen, in mehrzeiligen (NOTE) werden Zeilenumbrüche zu "\n".
  def text(value, multiline: false)
    value = value.to_s.gsub(/\r\n?/, "\n")
    value = multiline ? value.gsub(/[[:cntrl:]&&[^\n]]/, '') : value.gsub(/[[:space:][:cntrl:]]+/, ' ')
    value.strip
         .gsub(/[\\,;]/) { |char| "\\#{char}" }
         .gsub("\n", '\n')
  end

  # URI-Werte werden nicht escaped, dürfen aber keine Steuerzeichen enthalten
  def uri(value)
    value.to_s.gsub(/[[:cntrl:][:space:]]/, '')
  end

  # Lange Zeilen falten, ohne UTF-8-Zeichen zu zerteilen
  def fold(line)
    parts = [+'']
    line.each_char do |char|
      limit = parts.one? ? MAX_LINE_BYTES : MAX_LINE_BYTES - 1
      parts << +'' if parts.last.bytesize + char.bytesize > limit
      parts.last << char
    end
    parts.join("\r\n ")
  end
end
