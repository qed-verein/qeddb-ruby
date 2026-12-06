require 'test_helper'

class PersonVcardTest < ActiveSupport::TestCase
  FullAccess = Struct.new(:show_email?, :show_birthday?, :view_addresses?, :view_contacts?)

  setup do
    @person = people(:person2)
    @all = FullAccess.new(true, true, true, true)
    @none = FullAccess.new(false, false, false, false)
  end

  def lines(vcard)
    vcard.to_s.split("\r\n")
  end

  test 'produces a well-formed vCard 3.0 with CRLF line endings' do
    output = PersonVcard.new(@person, @all).to_s

    assert output.start_with?("BEGIN:VCARD\r\nVERSION:3.0\r\n")
    assert output.end_with?("END:VCARD\r\n")
    assert_not_includes output.gsub("\r\n", ''), "\n"
  end

  test 'only exports what the policy allows' do
    output = PersonVcard.new(@person, @none).to_s

    assert_includes output, 'FN:Carl Friedrich Gauß'
    %w[EMAIL BDAY ADR TEL NOTE URL IMPP].each do |field|
      assert_no_match(/^#{field}[;:]/, output)
    end
  end

  test 'escapes text values so user input cannot inject fields' do
    @person.last_name = "Gauß; Jr.,\r\nTEL:110\\"
    output = PersonVcard.new(@person, @none).to_s

    # Line break collapsed to a space, trailing backslash escaped to two backslashes
    assert_includes output, 'N:Gauß\; Jr.\, TEL:110\\\\;Carl Friedrich;;;'
    assert_no_match(/^TEL/, output)
  end

  test 'folds long lines at 75 bytes without splitting multibyte characters' do
    @person.last_name = 'ß' * 100
    output = PersonVcard.new(@person, @none).to_s

    output.split("\r\n").each do |line|
      assert_operator line.bytesize, :<=, 75
      assert_predicate line, :valid_encoding?
    end
    assert_includes output.gsub("\r\n ", ''), "FN:Carl Friedrich #{'ß' * 100}"
  end

  test 'maps contacts like the profile page does' do
    @person.contacts.destroy_all
    @person.contacts.create!(protocol: 'Telefon', identifier: '030 123')
    @person.contacts.create!(protocol: 'Handy', identifier: '0170 1')
    @person.contacts.create!(protocol: 'Telegram', identifier: 'gauss')
    @person.contacts.create!(protocol: 'Jabber', identifier: 'gauss@example.com')
    @person.contacts.create!(protocol: 'Email', identifier: 'zweit@example.com')
    @person.contacts.create!(protocol: 'Signal', identifier: 'a,b', priority: 1)
    @person.contacts.create!(protocol: 'Matrix', identifier: "line\nbreak", priority: 2)
    output = lines(PersonVcard.new(@person.reload, @all))

    assert_includes output, 'TEL;TYPE=VOICE:030 123'
    assert_includes output, 'TEL;TYPE=CELL:0170 1'
    assert_includes output, 'URL:https://t.me/gauss'
    assert_includes output, 'IMPP:xmpp:gauss@example.com'
    assert_includes output, 'EMAIL;TYPE=INTERNET:zweit@example.com'
    assert_includes output, 'NOTE:Signal: a\,b\nMatrix: line break'
  end

  test 'UID is stable and differs between people' do
    uid = PersonVcard.new(@person, @none).uid

    assert_equal uid, PersonVcard.new(Person.find(@person.id), @all).uid
    assert_not_equal uid, PersonVcard.new(people(:person1), @none).uid
    assert_match(/\Aurn:uuid:\h{8}-\h{4}-5\h{3}-\h{4}-\h{12}\z/, uid)
  end

  test 'UID depends on the configured namespace' do
    default_uid = PersonVcard.new(@person, @none).uid
    original = Rails.configuration.vcard_uid_namespace
    Rails.configuration.vcard_uid_namespace = '6ba7b810-9dad-11d1-80b4-00c04fd430c8'

    assert_not_equal default_uid, PersonVcard.new(@person, @none).uid
  ensure
    Rails.configuration.vcard_uid_namespace = original
  end

  test 'filename keeps umlauts but removes path characters' do
    @person.last_name = 'Gauß/../x'

    assert_equal 'Carl Friedrich Gauß_.._x.vcf', PersonVcard.new(@person, @none).filename
  end
end
