# Das Mailinglistenskript erzeugt die UnsubscribeToken und speichert dessen
# SHA-256-Hash in lowercase in der Datenbank. Mit denen kann man sich von
# außen ohne Anmeldung von Listen abmelden.

class UnsubscribeToken < ApplicationRecord
  self.primary_key = :token_digest

  belongs_to :mailinglist

  def self.digest(token)
    Digest::SHA256.hexdigest(token)
  end

  def expired?
    expires < Time.current
  end

  def subscribed?
    mailinglist.all_subscriptions.exists?(email_address: address, as_receiver: true)
  end

  def unsubscribe!
    Subscription.transaction do
      subscriptions = mailinglist.subscriptions.where(email_address: address)

      if mailinglist.receiver_group&.newsletter_subscribers?
        # Entferne eventuelle manuelle Einträge. Diese sind entweder
        # - die einzigen Einträge (für Externe),
        # - ein Hindernis für die normale Newsletter-Logik (bei Personen mit Account).
        # Das sorgt dafür, dass manuelle Newsletter-Sender (sollten nicht existieren) entfernt werden,
        # wenn sie unsubscriben. Das ist in Ordnung.
        subscriptions.find_each(&:destroy!)
        # Ohne Validierung, damit das Abmelden nicht an alten, ungültigen Personendaten scheitert
        Person.where(email_address: address).find_each { |person| person.update_attribute(:newsletter, false) } # rubocop:disable Rails/SkipsModelValidations
      else
        subscriptions.find_each { |subscription| subscription.update!(as_receiver: false) }

        # Wenn ein manueller Eintrag existiert, wurde der eben auf falsch gesetzt. Also braucht
        # man für automatische Subscriptions nur einen manuellen, falls nicht schon einer existiert.
        if subscriptions.none? && subscribed?
          automatic = mailinglist.all_subscriptions.find_by(email_address: address)
          mailinglist.subscriptions.create!(
            email_address: address,
            first_name: automatic&.first_name,
            last_name: automatic&.last_name,
            as_sender: automatic&.as_sender || false,
            as_moderator: automatic&.as_moderator || false,
            as_receiver: false
          )
        end
      end

      UnsubscribeToken.where(mailinglist: mailinglist, address: address).delete_all
    end
  end
end
