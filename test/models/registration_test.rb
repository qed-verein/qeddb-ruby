require 'test_helper'

class RegistrationTest < ActiveSupport::TestCase
  setup do
    @event = events(:event_physikerkonferenz)
    @person = people(:testmitglied)
  end

  def new_registration(**attributes)
    registration = Registration.new(event: @event, person: @person, **attributes)
    registration.set_defaults
    registration
  end

  test 'new registration is valid if accepted cost matches event cost' do
    registration = new_registration(accepted_cost: @event.cost)

    assert_predicate registration, :valid?
  end

  test 'new registration is invalid if accepted cost differs from event cost' do
    registration = new_registration(accepted_cost: @event.cost - 1)

    assert_not registration.valid?
    assert_includes registration.errors[:base],
                    I18n.t('validations.registration.accepted_cost_must_match_event_cost')
  end

  test 'new registration is invalid without accepted cost' do
    registration = new_registration

    assert_not registration.valid?
    assert_includes registration.errors[:base],
                    I18n.t('validations.registration.accepted_cost_must_match_event_cost')
  end

  test 'existing registration stays valid when event cost changes' do
    registration = new_registration(accepted_cost: @event.cost)
    registration.save!

    @event.update!(cost: @event.cost + 10)
    registration.reload

    assert_predicate registration, :valid?
    assert_not_equal @event.cost, registration.accepted_cost
  end
end
