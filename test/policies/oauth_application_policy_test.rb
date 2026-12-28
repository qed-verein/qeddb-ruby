require 'test_helper'

class OauthApplicationPolicyTest < ActiveSupport::TestCase
  def policy_for(user, mode)
    OauthApplicationPolicy.new(ApplicationController::UserContext.new(user, mode), OauthApplication)
  end

  test 'only activated admins in privileged mode manage clients' do
    assert_predicate policy_for(people(:admin), 'privileged'), :index?
    assert_not policy_for(people(:admin), 'standard').index?
    assert_not policy_for(people(:testvorstand), 'privileged').index?
    assert_not policy_for(people(:testmitglied), 'privileged').index?
    deactivated = people(:admin)
    deactivated.update_columns(active: false) # rubocop:disable Rails/SkipsModelValidations
    assert_not policy_for(deactivated, 'privileged').index?
  end
end
