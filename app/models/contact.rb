# Die Klasse "Contact" verwaltet eine Kontaktmöglichkeit, wie zum Beispiel
# eine Telefonnummer, oder eine XMPP-Adresse.

class Contact < ApplicationRecord
  # Versionskontrolle
  has_paper_trail

  # Zu dieser Person gehört der Kontakt
  belongs_to :person

  # Validierungen
  validates :protocol, :identifier, presence: true
  validates :protocol, length: { maximum: 30 }
  validates :identifier, length: { maximum: 200 }
  validates :priority, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_blank: true

  # Ordne Kontakte standardmäßig nach Priorität
  default_scope { order(:priority) }
  # TODO: Validierung für Email etc.

  PHONE_PROTOCOLS = %w[telefon mobil handy].freeze
  MOBILE_PROTOCOLS = %w[mobil handy].freeze

  def protocol_key
    protocol.to_s.split.first.to_s.downcase
  end

  def phone?
    PHONE_PROTOCOLS.include?(protocol_key)
  end

  def mobile?
    MOBILE_PROTOCOLS.include?(protocol_key)
  end

  def object_name
    person ? person.full_name : 'Contact'
  end
end
