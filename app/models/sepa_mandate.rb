# Klasse, um Sepa-Lastschriftmandate zu speichern und Personen zuzuordnen.

class SepaMandate < ApplicationRecord
  # Versionskontrolle
  has_paper_trail

  # Zu dieser Person gehört das SEPA-Mandat
  belongs_to :person

  enum :sequence_type, { first_use: 'first_use', recurring_use: 'recurring_use' }
  # Validierungen
  validates :mandate_reference, :signature_date, :iban, :bic, :name_account_holder, :sequence_type,
            presence: true

  def use_mandate
    update(sequence_type: :recurring_use)
  end

  def object_name
    (person ? person.full_name : 'Unknown person').to_s
  end

  # TODO: IBAN-Validierung?
end
