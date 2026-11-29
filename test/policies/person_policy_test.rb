require 'test_helper'

class PersonPolicyTest < ActiveSupport::TestCase
  setup do
    @member = people(:testmitglied)
    @person = people(:person2)
  end

  def policy_for(user, person)
    PersonPolicy.new(ApplicationController::UserContext.new(user, nil), person)
  end

  test 'members see nothing of unpublished profiles' do
    @person.assign_attributes(publish: false, publish_email: true, publish_birthday: true)
    policy = policy_for(@member, @person)

    assert_not policy.view_public?
    assert_not policy.show_email?
    assert_not policy.show_birthday?
  end

  test 'members see email and birthday of published profiles only if published' do
    @person.assign_attributes(publish: true, publish_email: false, publish_birthday: false)

    assert_not policy_for(@member, @person).show_email?
    assert_not policy_for(@member, @person).show_birthday?

    @person.assign_attributes(publish_email: true, publish_birthday: true)

    assert_predicate policy_for(@member, @person), :show_email?
    assert_predicate policy_for(@member, @person), :show_birthday?
  end

  test 'people always see their own email and birthday' do
    @member.assign_attributes(publish: false, publish_email: false, publish_birthday: false)
    policy = policy_for(@member, @member)

    assert_predicate policy, :show_email?
    assert_predicate policy, :show_birthday?
  end
end
