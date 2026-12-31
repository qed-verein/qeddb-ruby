require 'test_helper'

class UnsubscribeTokenCleanupJobTest < ActiveJob::TestCase
  test 'deletes expired tokens and keeps all others' do
    expired = unsubscribe_tokens(:unsubscribe_expired)
    valid = UnsubscribeToken.where.not(token_digest: expired.token_digest).pluck(:token_digest)
    assert_not_empty valid

    UnsubscribeTokenCleanupJob.perform_now

    assert_equal valid.sort, UnsubscribeToken.pluck(:token_digest).sort
  end

  test 'only deletes a token once its expiry time has passed' do
    freeze_time
    token = unsubscribe_tokens(:unsubscribe_akademie_2026_austausch)
    token.update!(expires: Time.current)

    UnsubscribeTokenCleanupJob.perform_now
    assert UnsubscribeToken.exists?(token.token_digest)

    travel 1.second
    UnsubscribeTokenCleanupJob.perform_now
    assert_not UnsubscribeToken.exists?(token.token_digest)
  end

  test 'is scheduled once a day in production' do
    task = production_recurring_task
    assert task.valid?, task.errors.full_messages.to_sentence

    # Ein ganzes Jahr, damit auch die Zeitumstellungen dabei sind
    time = Time.zone.local(2026, 1, 1)
    runs = Array.new(365) { time = task.next_time_after(time).in_time_zone }

    assert_equal (Date.new(2026, 1, 1)..Date.new(2026, 12, 31)).to_a, runs.map(&:to_date)
  end

  test 'the scheduled task enqueues the job' do
    assert_enqueued_with(job: UnsubscribeTokenCleanupJob) do
      production_recurring_task.enqueue(at: Time.current)
    end
  end

  private

  # recurring.yml hat nur einen Abschnitt für production, deshalb laden wir den hier explizit
  def production_recurring_task
    config = ActiveSupport::ConfigurationFile.parse(Rails.root.join('config/recurring.yml')).deep_symbolize_keys
    key, options = config.fetch(:production).find { |_, task| task[:class] == 'UnsubscribeTokenCleanupJob' }
    assert key, 'UnsubscribeTokenCleanupJob is missing in config/recurring.yml'
    SolidQueue::RecurringTask.from_configuration(key, **options)
  end
end
