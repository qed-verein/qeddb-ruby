class UnsubscribeTokenCleanupJob < ApplicationJob
  queue_as :default

  def perform(*)
    UnsubscribeToken.where(expires: ...Time.current).destroy_all
  end
end
