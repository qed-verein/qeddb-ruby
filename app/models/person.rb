# Diese Klasse "Person" verwaltet alle Personen in der Mitgliederdatenbank.
# Dazu zählen nicht nur Vereinsmitglieder, sondern auch Externe.
# Daneben ist die Klasse "Person" auch für das Loginmanagement zuständig.
# Dies tun wir jedoch nicht selber, sondern benutzen hierfür das Paket "Sorcery".

class Person < ApplicationRecord
  include GeneralHelpers

  # Alle Änderungen an Person werden gespeichert. Hierzu benutzen wir das Paket "PaperTrail".
  has_paper_trail skip: %i[crypted_password salt reset_password_token]

  # Diese Klasse ist für das Loginmanagement zuständig. Hierzu benutzen wir das Paket "Sorcery".
  authenticates_with_sorcery!

  # Alle Adressen, Kontakte und Zahlungen, welche zu einer Person gehören
  has_many :addresses, as: :addressable, inverse_of: :addressable, dependent: :destroy
  has_many :contacts, dependent: :destroy
  has_many :payments, dependent: :destroy
  has_one :sepa_mandate, dependent: :destroy

  # Liste alle Anmeldungen dieser Person auf (einschließlich Absagen, Warteliste etc)
  has_many :registrations, -> { includes('event').order('events.start DESC') },
           dependent: :destroy, inverse_of: :person
  # Liste die zugehörigen Veranstaltungen aller Anmeldungen auf
  has_many :events, through: :registrations

  # Diese Veranstaltungen werden von der Person organisiert
  has_many :organized_events, -> { where(registrations: { organizer: true }) },
           source: :event, through: :registrations, inverse_of: :organizers
  # An diesen Veranstaltungen hat die Person teilgenommen oder nimmt voraussichtlich teil
  has_many :participated_events, -> { where(registrations: { status: %i[pending confirmed] }) },
           source: :event, through: :registrations, inverse_of: :participants

  # In diese Gruppen wird die Person explizit eingetragen (siehe Group)
  has_many :affiliations, as: :groupable, inverse_of: :groupable, dependent: :destroy

  # Alle Gruppen, in welche diese Person eingetragen ist (auch indirekt)
  def groups
    Group.joins('INNER JOIN recursive_members AS r ON r.group_id = groups.id').where('r.person_id' => id)
  end

  # Daten zu Adressen, Kontakten und Zahlungen werden ebenfalls mit Person gespeichert
  accepts_nested_attributes_for :addresses, allow_destroy: true, reject_if: proc { |a| reject_blank_entries? a }
  accepts_nested_attributes_for :contacts, allow_destroy: true, reject_if: proc { |a| reject_blank_entries? a }
  accepts_nested_attributes_for :payments, allow_destroy: true, reject_if: proc { |a| reject_blank_entries? a }
  accepts_nested_attributes_for :sepa_mandate, allow_destroy: true, reject_if: proc { |a| reject_blank_entries? a }

  enum :gender, { male: 'male', female: 'female', diverse: 'diverse' }

  # Validierungen
  validates :first_name, :last_name, presence: true, length: { maximum: 50 }
  validates :account_name, :email_address, presence: true, if: :active
  validates :account_name, uniqueness: { allow_blank: true }

  validates :password, length: { minimum: 6 }, if: -> { new_record? || changes[:crypted_password] }, allow_blank: true
  validates :password, confirmation: true, if: -> { new_record? || changes[:crypted_password] }
  validates :password_confirmation, presence: true, if: lambda {
    new_record? || changes[:crypted_password]
  }, allow_blank: true

  validates :gender, inclusion: { in: genders.keys }, allow_blank: true
  validates :email_address, :railway_station, :railway_discount, :meal_preference, length: { maximum: 200 }
  validates :comment, length: { maximum: 1000 }
  validate :time_ordering

  # Validiere Eintritt vor Austritt, falls einer der Werte angegeben ist
  def time_ordering
    return if joined.blank? || quitted.blank? || joined <= quitted

    errors.add :joined, " muss früher als #{Person.human_attribute_name :quitted} sein"
  end

  # Berechne das Ende des bezahlten Zeitraums
  def paid_until_function
    now = Time.current
    maximal_gap = 1.week # Vermeidet Lücken vom 31.12 -> 1.1

    # TODO: Fördermitgliedschaft
    intervals = payments.where(payment_type: %i[regular_member free_member sponsor_and_member]).pluck(:start, :end)
    times = intervals.map do |s, e|
      [[s.to_time - maximal_gap, 1], [e.to_time, -1]]
    end.flatten(1).sort

    # Die Mitgliedschaft ist bis zum Ende des Beitrittsjahres kostenlos
    return joined&.end_of_year if intervals.empty?

    # Suche eine lückenlose Überlappung von bezahlten Intervallen
    # TODO Was tun, wenn Lücken in bezahlten Zeiträumen sind
    sum = 0
    pu = nil
    times.each do |time, add|
      sum += add
      if sum.zero?
        pu = time
        return pu if time >= now
      end
    end
    pu
  end

  # Berechnet, bis wann der Benutzer noch ein Mitglied ist
  def member_until_function
    [paid_until && (paid_until + Rails.configuration.max_deferred_payment), quitted].compact.min
  end

  # Berechnet, bis wann der Benutzer gezahlt hat.
  def compute_membership_status
    self.paid_until = paid_until_function
    self.member_until = member_until_function
  end

  # Nummeriert die Adress- und Kontaktangaben zum Eintragen in die Datenbank durch
  def give_priority_numbers
    addresses.each_with_index { |address, index| address.priority = 1 + index }
    contacts.each_with_index { |contact, index| contact.priority = 1 + index }
  end

  def set_salt
    account_name
  end

  # Hack, weil Gallery usw. bislang nur den Benutzernamen zum Salzen benutzen
  def encrypt_password
    config = sorcery_config
    send(:"#{config.salt_attribute_name}=", account_name) unless config.salt_attribute_name.nil?
    send(:"#{config.crypted_password_attribute_name}=",
         self.class.encrypt(send(config.password_attribute_name), account_name))
  end

  # Standardwerte setzen
  after_initialize :set_defaults
  before_save :give_priority_numbers
  before_save :compute_membership_status
  after_update :sync_registration_preferences

  # Dies ist ein Standardscope und sorgt dafür, dass Personen nach Nachname sortiert sind
  default_scope { order(:last_name) }

  # ********************
  # * Mitgliederstatus *
  # ********************

  def member?
    member_at_time?(Time.current)
  end

  def member_at_time?(time)
    !joined.nil? && joined.to_time <= time &&
      !member_until.nil? && member_until > time &&
      (archived_at.nil? || archived_at > time)
  end

  # Leute mit Attribut active=true können sich einloggen (-> siehe Sorcery)
  def active_for_authentication?
    active
  end

  # Ist die Person ein Admin?
  def admin?
    @is_admin = Group.find_by(kind: :admins).member?(self) if @is_admin.nil?
    @is_admin
  end

  # Ist die Person ein Kassenwart?
  def treasurer?
    @is_treasurer = Group.find_by(kind: :treasurers).member?(self) if @is_treasurer.nil?
    @is_treasurer
  end

  # Ist die Person im Vorstand (inkl. Kassenwart)?
  def board_member?
    @is_board_member = Group.find_by(kind: :board_members).member?(self) || treasurer? if @is_board_member.nil?
    @is_board_member
  end

  # Gehört diese Person zu den Kassenprüfenden?
  def auditor?
    @is_auditor = Group.find_by(kind: :auditors).member?(self) if @is_auditor.nil?
    @is_auditor
  end

  # Ist die Person ein Orga der Veranstaltung?
  def organizer?(event)
    organized_events.exists?(event.id)
  end

  # Ist die Person ein Orga für eine andere Person auf einer
  # derzeit aktiven Veranstaltung
  def organizer_of_person_now?(person)
    organized_events.still_organizable.ids.intersect?(person.events.ids)
  end

  # Ist die Person ein momentan tätiger Orga für eine aktive Veranstaltung
  def organizing_now?
    organized_events.still_organizable.exists?
  end

  # Hat sich diese Person zu dieser Veranstaltung angemeldet
  def registered?(event)
    events.exists?(event.id)
  end

  # Nimmt diese Person tatsächlich an der Veranstaltung teil
  def participant?(event)
    participated_events.exists?(event.id)
  end

  # ***************************************************

  # Liefert den vollen Namen einer Person zurück
  def full_name
    "#{first_name} #{last_name}"
  end

  def reference_line
    asciify full_name
  end

  # Liefert die Hauptadresse mit der höchsten Priorität
  def main_address
    addresses.min_by(&:priority)
  end

  # Liefert die Handynummer mit der höchsten Priorität
  def mobile_number
    contact = contacts.sort_by(&:priority).select { |c| /mobil|handy/i.match(c.protocol) }.first
    return nil if contact.nil?

    contact.identifier
  end

  def set_defaults
    self.active = true if active.nil?
    self.meal_preference = '' if meal_preference.nil?
    self.comment = '' if comment.nil?
    self.newsletter = false if newsletter.nil?
    self.publish = false if publish.nil?
    self.publish_birthday = false if publish_birthday.nil?
    self.publish_email = false if publish_email.nil?
    self.publish_address = false if publish_address.nil?
  end

  def object_name
    full_name
  end

  PREFERENCE_SYNC = {
    railway_station: { station_departure: 'events.end >= :today',
                       station_arrival: 'events.start > :today' },
    railway_discount: { railway_discount: 'events.end >= :today' },
    meal_preference: { meal_preference: 'events.deadline >= :today' }
  }.freeze

  def sync_registration_preferences
    PREFERENCE_SYNC.each do |attr, targets|
      next unless saved_change_to_attribute?(attr)

      targets.each do |column, condition|
        registrations.joins(:event).where(condition, today: Date.current)
                     .update_all(column => self[attr]) # rubocop:disable Rails/SkipsModelValidations
      end
    end
  end
end
