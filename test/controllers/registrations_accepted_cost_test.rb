require 'test_helper'

class RegistrationsAcceptedCostTest < ActionDispatch::IntegrationTest
  setup do
    @event = events(:event_physikerkonferenz)
    # Unsere host-Einstellung ist etwas komisch und macht das notwendig.
    url_options = Rails.application.config.action_controller.default_url_options
    host! "#{url_options[:host]}:#{url_options[:port]}"
  end

  def login(person)
    post login_path, params: { account_name: person.account_name, password: 'mypassword' }
  end

  def registration_params(**extra)
    { registration: { nights_stay: 0, terms_of_service: '1', **extra } }
  end

  test 'self registration stores the accepted cost' do
    member = people(:testmitglied)
    login member

    assert_difference -> { Registration.count }, 1 do
      post event_register_self_path(@event), params: registration_params(accepted_cost: @event.cost)
    end

    assert_redirected_to event_path(@event)
    assert_equal @event.cost, Registration.find_by(event: @event, person: member).accepted_cost
  end

  test 'self registration fails if the accepted cost is outdated' do
    login people(:testmitglied)

    assert_no_difference -> { Registration.count } do
      post event_register_self_path(@event), params: registration_params(accepted_cost: @event.cost - 1)
    end

    assert_response :success
    assert_includes response.body, I18n.t('validations.registration.accepted_cost_must_match_event_cost')
  end

  test 'self registration fails without accepted cost' do
    login people(:testmitglied)

    assert_no_difference -> { Registration.count } do
      post event_register_self_path(@event), params: registration_params
    end

    assert_response :success
  end

  test 'self registration form submits the current event cost' do
    login people(:testmitglied)
    get event_register_self_path(@event)

    assert_response :success
    assert_select 'input[type=hidden][name="registration[accepted_cost]"][value=?]', @event.cost.to_s
  end

  test 'registration by organizer sets the accepted cost to the event cost' do
    login people(:admin)
    post '/admin/privileged_mode'
    person = people(:testextern)

    assert_difference -> { Registration.count }, 1 do
      post event_register_person_path(@event, person), params: registration_params(accepted_cost: 1)
    end

    registration = Registration.find_by(event: @event, person: person)

    assert_redirected_to registration_path(registration)
    assert_equal @event.cost, registration.accepted_cost
  end
end
