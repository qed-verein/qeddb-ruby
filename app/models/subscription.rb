# Die Klasse "Subscription" dient zur Verwaltung eines einzelnen Emailabonnements.

class Subscription < ApplicationRecord
  # Versionskontrolle
  has_paper_trail

  # Zu diesem Verteiler gehört das Abonnement
  belongs_to :mailinglist
  # Pro Verteiler nur ein manueller Eintrag je Adresse, sonst wären die Rechte nicht eindeutig
  validates :email_address, presence: true, uniqueness: { scope: :mailinglist_id, case_sensitive: false }

  # Ordne Abonnements standardmäßig alphabetisch
  default_scope { order('LOWER(email_address) ASC') }

  def object_name
    "#{mailinglist ? mailinglist.title : 'Unknown mailinglist'} » #{email_address}"
  end
end
