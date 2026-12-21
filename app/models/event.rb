# Die Klasse "Event" verwaltet eine Veranstaltung, zu der sich Personen anmelden können.
class Event < ApplicationRecord
  include GeneralHelpers

  # Versionskontrolle
  has_paper_trail

  include EventsHelper

  # Standardmäßig Veranstaltungen absteigend nach Datum ordnen
  default_scope { order(start: :desc) }

  # Alle Anmeldungen für diese Veranstaltung
  has_many :registrations, -> { includes(:person).order('people.last_name') },
           dependent: :destroy, inverse_of: :event
  # Die zugehörigen Personen dieser Anmeldungen
  has_many :people, through: :registrations

  # Alle Teilis dieser Veranstaltung (ohne Absagen/Dummy-Anmeldungen usw.)
  has_many :participants, -> { where(registrations: { status: Registration::PARTICIPANT_STATUS }) },
           source: :person, through: :registrations
  # Alle Orgas dieser Veranstaltung
  has_many :organizers, -> { where(registrations: { organizer: true }) },
           source: :person, through: :registrations

  has_many :event_payments, dependent: :destroy

  # Mailinglisten der Veranstaltung (Orgas, Teilis, Austausch)
  has_many :mailinglists, dependent: nil

  # Rechtegruppen für Orgas und Teilis
  has_one :organizer_group, lambda {
    where(kind: :organizers)
  }, class_name: 'Group', dependent: :destroy, inverse_of: :event
  has_one :participant_group, lambda {
    where(kind: :participants)
  }, class_name: 'Group', dependent: :destroy, inverse_of: :event

  # ~ has_one :organizer_mailing_list, :through :organizer_group, class_name: 'Mailinglist'
  # ~ has_one :participant_mailing_list, :through :participant_group,  class_name: 'Mailinglist'

  accepts_nested_attributes_for :event_payments, allow_destroy: true, reject_if: proc { |a| reject_blank_entries? a }

  # Verweis auf die Unterkunft
  belongs_to :hostel, optional: true

  validates :title, :start, :end, :max_participants, presence: true
  validates :title, length: { maximum: 100 }
  # first check the characters are a reasonable subset, to have a more useful error message
  validates :title, format: { with: /\A[\p{Latin}\p{Emoji} -]+\z/, message: I18n.t('validations.event.title.charset') }
  # then separately check it follows a reasonable format
  validates :title,
            format: { with: /\A[\p{Latin}\p{Emoji} -]+ \d{4}\z/, message: I18n.t('validations.event.title.format') }
  validates :homepage, length: { maximum: 200 }
  validate :time_ordering
  validates :cost, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true
  validates :max_participants, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :comment, length: { maximum: 1000 }
  validates :reference_line, length: { maximum: 25 }
  validates :reference_line,
            format: { with: /\A[a-zA-Z0-9 -]+\z/, message: I18n.t('validations.event.reference_line.charset') }
  validates :reference_line,
            format: { with: /\A[a-zA-Z0-9 -]+ \d{2}\z/, message: I18n.t('validations.event.reference_line.format') }
  attr_accessor :mailinglist_slug

  validates :mailinglist_slug, length: { maximum: 25 }, if: -> { new_record? }
  validates :mailinglist_slug,
            format: { with: /\A[a-z0-9-]+\z/,
                      message: I18n.t('validations.event.mailinglist_slug.charset') },
            if: -> { new_record? }
  validates :mailinglist_slug,
            format: { with: /\A[a-z0-9-]+\d{2}\z/,
                      message: I18n.t('validations.event.mailinglist_slug.format') },
            if: -> { new_record? }
  validate :max_participants_not_exceeded

  before_validation :set_defaults, if: -> { new_record? }
  after_create :create_groups, :create_mailinglists
  after_save :update_groups

  def set_defaults
    self.reference_line = create_reference_line if reference_line.blank?
    self.mailinglist_slug = create_mailinglist_slug if mailinglist_slug.blank?
  end

  # Zu jeder Veranstaltung existiert für die Orgas sowie die Teilis je eine Gruppe
  # Diese können anschließend im Rechtemanagement oder in den Mailverteilern weiterverwendet werden.
  # (siehe hierzu model/group.rb)
  def organizer_group_data(title)
    {
      title: format('Orgas von „%s“', title),
      description: format('Alle Orgas der Veranstaltung „%s“', title),
      event: self, kind: :organizers
    }
  end

  def participant_group_data(title)
    {
      title: format('Teilis von „%s“', title),
      description: format('Alle Teilis der Veranstaltung „%s“', title),
      event: self, kind: :participants
    }
  end

  def create_groups
    Group.create!(organizer_group_data(title))
    Group.create!(participant_group_data(title))
  end

  def organizer_mailinglist_data(email)
    {
      title: format('%s-orgas', email),
      description: format('Mailingliste für Orgas der Veranstaltung „%s“', title),
      sender_display_name: format('Orgas %s', title),
      kind: 'organizers',
      event: self,
      moderation_state: 'never',
      receiver_group: organizer_group,
      can_unsubscribe: false
    }
  end

  def participant_mailinglist_data(email)
    {
      title: format('%s-teilis', email),
      description: format('Mailingliste für Ankündigungen an Teilis der Veranstaltung „%s“', title),
      sender_display_name: format('Teilis %s', title),
      kind: 'participants',
      event: self,
      moderation_state: 'unknown_senders',
      sender_group: organizer_group,
      receiver_group: participant_group,
      moderator_group: organizer_group,
      can_unsubscribe: false
    }
  end

  def exchange_mailinglist_data(email)
    {
      title: format('%s-austausch', email),
      description: format('Mailingliste zum Austausch unter den Teilis der Veranstaltung „%s“', title),
      sender_display_name: format('Austausch %s', title),
      kind: 'exchange',
      event: self,
      moderation_state: 'unknown_senders',
      sender_group: participant_group,
      receiver_group: participant_group,
      moderator_group: organizer_group,
      can_unsubscribe: true
    }
  end

  def create_mailinglists
    return if mailinglist_slug.blank?

    Mailinglist.create!(organizer_mailinglist_data(mailinglist_slug))
    Mailinglist.create!(participant_mailinglist_data(mailinglist_slug))
    Mailinglist.create!(exchange_mailinglist_data(mailinglist_slug))
  end

  def update_groups
    organizer_group.update(organizer_group_data(title))
    participant_group.update(participant_group_data(title))
  end

  # Sind Anmeldungen derzeit möglich?
  def can_create_registration?
    !full? && !deadline_missed?
  end

  # Können Anmeldungen von Teilis geändert werden?
  def can_edit_registration?
    # Teilis dürfen ihre eigenen Daten bis Veranstaltungsende ändern
    !ended?
  end

  def ended?
    !self.end.nil? && Date.current > self.end
  end

  # Prüft, ob die Veranstaltung schon ausgebucht ist
  def full?
    max_participants.nil? || participants.count >= max_participants
  end

  # Ist der Anmeldeschluss schon vorbei
  def deadline_missed?
    !deadline.nil? && Date.current > deadline
  end

  # Ist die Veranstaltung derzeit noch von Orgas bearbeitbar
  def still_organizable?
    Event.still_organizable.exists?(id: id)
  end

  # Ist die Veranstaltung derzeit noch von Orgas bearbeitbar
  scope :still_organizable, lambda {
    where('? <= events.end', Rails.configuration.lock_event_after_end.ago.strftime('%F %X'))
  }

  # Die Emailadresse der Mailingliste dieser Veranstaltung mit der angegebenen Art
  def mailinglist_email_address(kind)
    mailinglist = mailinglists.find_by(kind: kind)
    mailinglist && "#{mailinglist.title}@#{Rails.configuration.mailinglist_domain}"
  end

  # Die Emailadresse der Orgas
  def organizer_email_address
    mailinglist_email_address(:organizers)
  end

  # Die Emailadresse für Ankündigungen an die Teilis (-teilis, bei alten Veranstaltungen -teilnehmer)
  def participant_email_address
    mailinglist_email_address(%i[participants participants_legacy])
  end

  # Die Emailadresse zum Austausch unter den Teilis (-austausch)
  def exchange_email_address
    mailinglist_email_address(:exchange)
  end

  def object_name
    title
  end

  def create_reference_line
    return nil if title.nil?

    ascii_title = asciify title
    ascii_title.gsub!(/\d{2}(\d{2})/, '\1')
    ascii_title
  end

  def create_mailinglist_slug
    return nil if title.nil?

    ascii_slug = asciify title
    ascii_slug.downcase!
    ascii_slug.gsub!(/[^a-z0-9 -]/, '')
    ascii_slug.gsub!(/ \d{2}(\d{2})/, '\1')
    ascii_slug
  end

  private

  def check_mailinglist_slug_for_spaces
    return if mailinglist_slug.nil?

    errors.add(:mailinglist_slug, 'darf keine Leerzeichen enthalten') if mailinglist_slug.include?(' ')
  end

  def check_reference_line; end

  # Überprüft, ob die angegebenen Zeiten für Anfang und Ende in der korrekten Reihenfolge sind.
  def time_ordering
    return if start.present? && self.end.present? && start <= self.end

    errors.add(:start, " muss früher als #{Event.human_attribute_name :end} sein")
  end

  # Stellt sicher, dass das Teililimit nicht kleiner als die Teilianzahl wird
  def max_participants_not_exceeded
    return unless max_participants && participants.count > max_participants

    errors.add(:max_participants, ' darf nicht kleiner als die Anzahl der angemeldeten Teilis sein')
  end
end
