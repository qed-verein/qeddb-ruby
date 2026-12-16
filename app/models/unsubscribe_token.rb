# Das Mailinglistenskript erzeugt die UnsubscribeToken.
# Mit denen kann man sich von außen ohne Anmeldung von Listen abmelden

class UnsubscribeToken < ApplicationRecord
  self.primary_key = :token

  belongs_to :mailinglist

  def expired?
    expires < Time.current
  end

  def subscribed?
    mailinglist.all_subscriptions.exists?(email_address: address, as_receiver: true)
  end

  def unsubscribe!
    Subscription.transaction do
      subscriptions = mailinglist.subscriptions.where(email_address: address)
      if subscriptions.exists?
        subscriptions.find_each { |subscription| subscription.update!(as_receiver: false) }
      else
        # Automatische Empfänger müssen durch einen manuellen Eintrag entfernt werden.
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

      UnsubscribeToken.where(mailinglist: mailinglist, address: address).delete_all
    end
  end
end
