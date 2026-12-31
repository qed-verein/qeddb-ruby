require 'test_helper'

class UnsubscribeTest < ActionDispatch::IntegrationTest
  ADDRESS = 'abmelden@example.com'.freeze

  def create_token(mailinglist, address: ADDRESS, expires: 1.day.from_now)
    raw_token = SecureRandom.urlsafe_base64(32)
    token = UnsubscribeToken.create!(token_digest: Digest::SHA256.hexdigest(raw_token), address: address,
                                     expires: expires, mailinglist: mailinglist)
    raw_tokens[token] = raw_token
    token
  end

  def raw_tokens
    @raw_tokens ||= {}
  end

  def create_mailinglist(receiver_group)
    Mailinglist.create!(title: 'abmeldetest', kind: :manual, moderation_state: :never,
                        receiver_group: receiver_group, can_unsubscribe: true)
  end

  setup do
    @mailinglist = mailinglists(:mailinglist_akademie_2026_austausch)
  end

  test 'GET only shows a confirmation and does not unsubscribe' do
    @mailinglist.subscriptions.create!(email_address: ADDRESS, as_receiver: true)
    token = create_token(@mailinglist)

    get unsubscribe_path(raw_tokens[token])

    assert_response :success
    assert_select 'form[action=?]', unsubscribe_path(raw_tokens[token])
    assert @mailinglist.subscriptions.find_by(email_address: ADDRESS).as_receiver
  end

  test 'POST disables an existing manual subscription' do
    @mailinglist.subscriptions.create!(email_address: ADDRESS, as_receiver: true, as_sender: true)
    token = create_token(@mailinglist)

    post unsubscribe_path(raw_tokens[token])

    assert_response :success
    subscription = @mailinglist.subscriptions.find_by(email_address: ADDRESS)
    assert_not subscription.as_receiver
    assert subscription.as_sender
  end

  test 'POST deletes all tokens for this address and mailinglist' do
    token = create_token(@mailinglist)
    other = create_token(@mailinglist)
    other_list = create_token(mailinglists(:mailinglist_fruehaka_2026_austausch))

    post unsubscribe_path(raw_tokens[token])

    assert_response :success
    assert_not UnsubscribeToken.exists?(token.token_digest)
    assert_not UnsubscribeToken.exists?(other.token_digest)
    assert UnsubscribeToken.exists?(other_list.token_digest)

    post unsubscribe_path(raw_tokens[token])
    assert_response :not_found
  end

  test 'POST creates an overriding entry for automatic receivers' do
    mailinglist = create_mailinglist(groups(:group_member))
    person = people(:testadmin)
    token = create_token(mailinglist, address: person.email_address)
    assert_predicate token, :subscribed?

    assert_difference -> { mailinglist.subscriptions.count }, 1 do
      post unsubscribe_path(raw_tokens[token])
    end

    assert_response :success
    subscription = mailinglist.subscriptions.find_by(email_address: person.email_address)
    assert_not subscription.as_receiver
    assert_equal person.first_name, subscription.first_name
    assert_equal person.last_name, subscription.last_name
    assert_not token.subscribed?
  end

  test 'POST does not duplicate the manual entry of an automatic receiver' do
    mailinglist = create_mailinglist(groups(:group_member))
    address = people(:testadmin).email_address
    mailinglist.subscriptions.create!(email_address: address, as_receiver: true)
    token = create_token(mailinglist, address: address)

    assert_no_difference -> { mailinglist.subscriptions.count } do
      post unsubscribe_path(raw_tokens[token])
    end

    assert_response :success
    assert_not mailinglist.subscriptions.find_by(email_address: address).as_receiver
    assert_not token.subscribed?
  end

  test 'POST does not create an entry for addresses which are not subscribed' do
    token = create_token(@mailinglist)

    assert_no_difference -> { @mailinglist.subscriptions.count } do
      post unsubscribe_path(raw_tokens[token])
    end

    assert_response :success
  end

  test 'POST clears the newsletter flag without creating an entry' do
    mailinglist = create_mailinglist(groups(:group_newsletter_subscribers))
    person = people(:testadmin)
    person.update!(newsletter: true)
    token = create_token(mailinglist, address: person.email_address)
    assert_predicate token, :subscribed?

    assert_no_difference -> { mailinglist.subscriptions.count } do
      post unsubscribe_path(raw_tokens[token])
    end

    assert_response :success
    assert_not person.reload.newsletter
    assert_not token.subscribed?

    # Den Newsletter kann man danach wieder abonnieren
    person.update!(newsletter: true)
    assert_predicate token, :subscribed?
  end

  test 'POST on the newsletter removes manual entries so that people can subscribe again' do
    mailinglist = create_mailinglist(groups(:group_newsletter_subscribers))
    person = people(:testadmin)
    person.update!(newsletter: true)
    mailinglist.subscriptions.create!(email_address: person.email_address, as_receiver: true)
    token = create_token(mailinglist, address: person.email_address)

    post unsubscribe_path(raw_tokens[token])

    assert_response :success
    assert_not mailinglist.subscriptions.exists?(email_address: person.email_address)
    assert_not person.reload.newsletter
    assert_not token.subscribed?

    person.update!(newsletter: true)
    assert_predicate token, :subscribed?
  end

  test 'POST on the newsletter removes manual entries of addresses without a person' do
    mailinglist = create_mailinglist(groups(:group_newsletter_subscribers))
    mailinglist.subscriptions.create!(email_address: ADDRESS, as_receiver: true)
    token = create_token(mailinglist)

    post unsubscribe_path(raw_tokens[token])

    assert_response :success
    assert_not mailinglist.subscriptions.exists?(email_address: ADDRESS)
  end

  test 'POST clears the newsletter flag of people with invalid data' do
    mailinglist = create_mailinglist(groups(:group_newsletter_subscribers))
    person = people(:testadmin)
    person.update_columns(newsletter: true, first_name: '') # rubocop:disable Rails/SkipsModelValidations
    assert_not person.valid?
    token = create_token(mailinglist, address: person.email_address)

    post unsubscribe_path(raw_tokens[token])

    assert_response :success
    assert_not person.reload.newsletter
  end

  test 'POST on other mailinglists keeps the newsletter flag' do
    mailinglist = create_mailinglist(groups(:group_member))
    person = people(:testadmin)
    person.update!(newsletter: true)
    token = create_token(mailinglist, address: person.email_address)

    post unsubscribe_path(raw_tokens[token])

    assert_response :success
    assert person.reload.newsletter
  end

  test 'POST works for mailinglists without receiver group' do
    mailinglist = create_mailinglist(nil)
    mailinglist.subscriptions.create!(email_address: ADDRESS, as_receiver: true)
    token = create_token(mailinglist)

    post unsubscribe_path(raw_tokens[token])

    assert_response :success
    assert_not mailinglist.subscriptions.find_by(email_address: ADDRESS).as_receiver
  end

  test 'works without login and without CSRF token (RFC 8058)' do
    ActionController::Base.allow_forgery_protection = true
    token = create_token(@mailinglist)

    post unsubscribe_path(raw_tokens[token]), params: { 'List-Unsubscribe' => 'One-Click' }

    assert_response :success
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  test 'expired and unknown tokens are rejected' do
    token = create_token(@mailinglist, expires: 1.minute.ago)

    post unsubscribe_path(raw_tokens[token])
    assert_response :not_found

    post unsubscribe_path('does-not-exist')
    assert_response :not_found

    assert_not @mailinglist.subscriptions.exists?(email_address: ADDRESS)
  end

  test 'the stored digest does not work as a token' do
    token = create_token(@mailinglist)

    post unsubscribe_path(token.token_digest)

    assert_response :not_found
  end

  test 'mailinglists without can_unsubscribe are rejected' do
    mailinglist = mailinglists(:mailinglist_akademie_2026_teilis)
    token = create_token(mailinglist)

    post unsubscribe_path(raw_tokens[token])

    assert_response :forbidden
    assert_not mailinglist.subscriptions.exists?(email_address: ADDRESS)
  end
end
