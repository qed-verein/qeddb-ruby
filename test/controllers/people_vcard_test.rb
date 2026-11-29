require 'test_helper'

class PeopleVcardTest < ActionDispatch::IntegrationTest
  setup do
    member = people(:testmitglied)
    post login_path, params: { account_name: member.account_name, password: 'mypassword' }
  end

  test 'unpublished profiles cannot be downloaded by members' do
    get vcard_person_path(people(:person2))

    assert_redirected_to root_path
  end

  test 'members only get the public part' do
    person = people(:vcard_public)
    get vcard_person_path(person)

    assert_response :success
    assert_equal PersonVcard::MIME_TYPE, response.media_type
    assert_includes response.body, 'N:Noether;Emmy;;;'
    assert_match(/^UID:urn:uuid:/, response.body)
    assert_match(/^REV:\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ\r$/, response.body)
    %w[EMAIL BDAY ADR TEL NOTE URL IMPP].each do |field|
      assert_no_match(/^#{field}[;:]/, response.body, "#{field} must not be exported")
    end
    assert_not_includes response.body, person.meal_preference
    assert_not_includes response.body, person.comment
  end

  test 'published fields and contacts are exported' do
    person = people(:vcard_published)
    get vcard_person_path(person)

    assert_response :success
    assert_includes response.body, "EMAIL;TYPE=INTERNET,PREF:#{person.email_address}"
    assert_includes response.body, 'BDAY:1776-04-01'
    assert_includes response.body, 'ADR:;;Bunsenstraße 3;Göttingen;;37073;Deutschland'
    assert_includes response.body, 'TEL;TYPE=CELL:0170 1234567'
    # Telegram is not a phone number
    assert_no_match(/^TEL.*:vcard_published/, response.body)
    assert_includes response.body, 'URL:https://t.me/vcard_published'
    assert_includes response.body, 'NOTE:Matrix: SL_2(K)'
    assert_not_includes response.body, person.meal_preference
    assert_not_includes response.body, person.comment
  end

  test 'UID is stable across downloads' do
    person = people(:vcard_published)
    get vcard_person_path(person)
    first_uid = response.body[/^UID:.*$/]
    get vcard_person_path(person)

    assert_equal first_uid, response.body[/^UID:.*$/]
  end
end
