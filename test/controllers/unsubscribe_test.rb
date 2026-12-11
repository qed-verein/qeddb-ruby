require 'test_helper'

class UnsubscribeTest < ActionDispatch::IntegrationTest
  ADDRESS = 'abmelden@example.com'.freeze

  def create_token(mailinglist, expires: 1.day.from_now)
    UnsubscribeToken.create!(token: SecureRandom.hex(16), address: ADDRESS,
                             expires: expires, mailinglist: mailinglist)
  end

  setup do
    @mailinglist = mailinglists(:mailinglist_akademie_2026_austausch)
  end

  test 'GET only shows a confirmation and does not unsubscribe' do
    @mailinglist.subscriptions.create!(email_address: ADDRESS, as_receiver: true)
    token = create_token(@mailinglist)

    get unsubscribe_path(token.token)

    assert_response :success
    assert @mailinglist.subscriptions.find_by(email_address: ADDRESS).as_receiver
  end

  test 'POST disables an existing manual subscription' do
    @mailinglist.subscriptions.create!(email_address: ADDRESS, as_receiver: true, as_sender: true)
    token = create_token(@mailinglist)

    post unsubscribe_path(token.token)

    assert_response :success
    subscription = @mailinglist.subscriptions.find_by(email_address: ADDRESS)
    assert_not subscription.as_receiver
    assert subscription.as_sender
  end

  test 'POST deletes all tokens for this address and mailinglist' do
    token = create_token(@mailinglist)
    other = create_token(@mailinglist)
    other_list = create_token(mailinglists(:mailinglist_fruehaka_2026_austausch))

    post unsubscribe_path(token.token)

    assert_response :success
    assert_not UnsubscribeToken.exists?(token.token)
    assert_not UnsubscribeToken.exists?(other.token)
    assert UnsubscribeToken.exists?(other_list.token)

    post unsubscribe_path(token.token)
    assert_response :not_found
  end

  test 'POST creates an overriding entry for addresses without manual subscription' do
    token = create_token(@mailinglist)

    assert_difference -> { @mailinglist.subscriptions.count }, 1 do
      post unsubscribe_path(token.token)
    end

    assert_not @mailinglist.subscriptions.find_by(email_address: ADDRESS).as_receiver
  end

  test 'works without login and without CSRF token (RFC 8058)' do
    ActionController::Base.allow_forgery_protection = true
    token = create_token(@mailinglist)

    post unsubscribe_path(token.token), params: { 'List-Unsubscribe' => 'One-Click' }

    assert_response :success
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  test 'expired and unknown tokens are rejected' do
    token = create_token(@mailinglist, expires: 1.minute.ago)

    post unsubscribe_path(token.token)
    assert_response :not_found

    post unsubscribe_path('does-not-exist')
    assert_response :not_found

    assert_not @mailinglist.subscriptions.exists?(email_address: ADDRESS)
  end

  test 'mailinglists without can_unsubscribe are rejected' do
    mailinglist = mailinglists(:mailinglist_akademie_2026_teilis)
    token = create_token(mailinglist)

    post unsubscribe_path(token.token)

    assert_response :forbidden
    assert_not mailinglist.subscriptions.exists?(email_address: ADDRESS)
  end
end
