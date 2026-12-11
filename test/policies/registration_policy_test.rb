require 'test_helper'

class RegistrationPolicyTest < ActiveSupport::TestCase
  setup do
    @event = events(:event_physikerkonferenz)
  end

  def policy_for(user, registration, mode: 'standard')
    RegistrationPolicy.new(ApplicationController::UserContext.new(user, mode), registration)
  end

  test 'people may set the accepted cost of their own registration' do
    member = people(:testmitglied)
    policy = policy_for(member, Registration.new(event: @event, person: member))

    assert_predicate policy, :edit_self?
    assert_includes policy.permitted_attributes, :accepted_cost
  end

  test 'admins may not set the accepted cost of other registrations' do
    policy = policy_for(people(:admin), Registration.new(event: @event, person: people(:testmitglied)),
                        mode: 'privileged')

    assert_predicate policy, :edit_general?
    assert_not policy.edit_self?
    assert_not_includes policy.permitted_attributes, :accepted_cost
  end
end
