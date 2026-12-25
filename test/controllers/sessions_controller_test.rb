require 'test_helper'

class SessionsControllerTest < ActionDispatch::IntegrationTest
  setup do
    # Wie in default_url_options, sonst sind Redirects mit *_url (z.B. beim Logout) "fremde" Hosts
    host! 'localhost:3000'
    @person = people(:testmitglied)
  end

  test 'logout ends the session' do
    login
    get logout_path

    assert_redirected_to login_path

    get person_path(@person)

    assert_redirected_to login_path
  end

  test 'logout without a session does not log out the next login' do
    get logout_path

    assert_redirected_to login_path
    assert_equal I18n.t('sessions.destroy.complete'), flash[:notice]

    login

    assert_redirected_to root_path

    get person_path(@person)

    assert_response :success
  end

  test 'login leads to the page requested before' do
    get person_path(@person)

    assert_redirected_to login_path

    login

    assert_redirected_to person_path(@person)
  end

  test 'submitting the login form again while logged in leads to the start page' do
    login

    %w[mypassword wrong].each do |password|
      post login_path, params: { account_name: @person.account_name, password: password }

      assert_redirected_to root_path
      assert_equal I18n.t('sessions.new.already'), flash[:notice]
    end
  end

  private

  def login
    post login_path, params: { account_name: @person.account_name, password: 'mypassword' }
  end
end
