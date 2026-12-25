require 'test_helper'

# Wird eine Person deaktiviert, dürfen ihre laufenden Sessions nicht weiter funktionieren
class DeactivatedSessionTest < ActionDispatch::IntegrationTest
  setup do
    @admin = people(:admin)
    post login_path, params: { account_name: @admin.account_name, password: 'mypassword' }
  end

  test 'active people stay logged in' do
    get person_path(@admin)

    assert_response :success
  end

  test 'deactivated people are logged out' do
    set_active(false)
    get person_path(@admin)

    assert_redirected_to login_path
  end

  test 'reactivating a person does not revive the old session' do
    set_active(false)
    get person_path(@admin)
    set_active(true)
    get person_path(@admin)

    assert_redirected_to login_path
  end

  test 'deactivated people see the login form' do
    set_active(false)
    get login_path

    assert_response :success
  end

  test 'deactivated admins cannot manage OAuth clients' do
    set_active(false)
    get oauth_applications_path

    assert_redirected_to login_path
  end

  private

  def set_active(active) # rubocop:disable Naming/AccessorMethodName
    @admin.update_columns(active: active) # rubocop:disable Rails/SkipsModelValidations
  end
end
