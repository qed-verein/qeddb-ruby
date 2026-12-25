require 'test_helper'
require 'rake'

class DoorkeeperCleanupTest < ActiveSupport::TestCase
  setup do
    Rails.application.load_tasks unless Rake::Task.task_defined?('doorkeeper:db:cleanup')
  end

  test 'cleanup deletes only expired and revoked codes and tokens' do
    [OauthAccessGrant, OauthAccessToken].each do |model|
      create(model, created_at: 1.day.ago)
      create(model, revoked_at: 1.minute.ago)
    end
    valid = [create(OauthAccessGrant), create(OauthAccessToken)]

    Rake::Task['doorkeeper:db:cleanup'].invoke

    assert_equal valid, OauthAccessGrant.all + OauthAccessToken.all
  end

  private

  def create(model, **attributes)
    attributes[:redirect_uri] = 'https://wiki.qed-verein.de/callback' if model == OauthAccessGrant
    model.create!(application: oauth_applications(:testclient), resource_owner_id: people(:testmitglied).id,
                  expires_in: 5.minutes, scopes: 'openid', **attributes)
  end
end
