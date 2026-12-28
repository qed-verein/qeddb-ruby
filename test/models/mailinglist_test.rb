require 'test_helper'

class MailinglistTest < ActiveSupport::TestCase
  setup do
    @person = people(:testadmin)
    @mailinglist = Mailinglist.create!(title: 'vorrangtest', kind: :manual, moderation_state: :never,
                                       receiver_group: groups(:group_member))
  end

  def entries
    @mailinglist.all_subscriptions.where(email_address: @person.email_address).to_a
  end

  test 'group members are automatic receivers' do
    assert_equal 1, entries.size
    assert entries.first.as_receiver
    assert_not entries.first.as_sender
    assert_not entries.first.manual
  end

  test 'a manual entry replaces the automatic one' do
    @mailinglist.subscriptions.create!(email_address: @person.email_address, as_sender: true, as_receiver: false)

    assert_equal 1, entries.size
    assert_not entries.first.as_receiver
    assert entries.first.as_sender
    assert entries.first.manual
  end

  test 'a manual entry does not affect other addresses or mailinglists' do
    other = Mailinglist.create!(title: 'vorrangtest-2', kind: :manual, moderation_state: :never,
                                receiver_group: groups(:group_member))
    other.subscriptions.create!(email_address: @person.email_address, as_receiver: false)
    @mailinglist.subscriptions.create!(email_address: 'extern@example.com', as_receiver: false)

    assert_equal 1, entries.size
    assert entries.first.as_receiver
  end

  test 'people sharing an address result in a single entry' do
    people(:admin).update!(email_address: @person.email_address)

    assert_equal 1, entries.size
    assert_equal [@person, people(:admin)].map(&:first_name).min, entries.first.first_name
    assert entries.first.as_receiver
  end

  test 'the view does not depend on undefined GROUP BY behaviour' do
    connection = ActiveRecord::Base.connection
    old_mode = connection.select_value('SELECT @@SESSION.sql_mode')
    connection.execute("SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',ONLY_FULL_GROUP_BY')")

    assert_equal 1, entries.size
  ensure
    connection.execute("SET SESSION sql_mode = #{connection.quote(old_mode)}")
  end

  test 'an address can only be entered once per mailinglist' do
    @mailinglist.subscriptions.create!(email_address: 'extern@example.com')
    duplicate = @mailinglist.subscriptions.build(email_address: 'Extern@example.com')

    assert_not duplicate.valid?
    assert_raises(ActiveRecord::RecordNotUnique) { duplicate.save!(validate: false) }
  end
end
