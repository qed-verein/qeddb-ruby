require 'test_helper'

class EventTest < ActiveSupport::TestCase
  def default_event_hash
    { title: 'test 2002',
      start: Time.zone.local(2002, 2, 20),
      end: Time.zone.local(2002, 2, 22),
      deadline: Time.zone.local(2002, 1, 1),
      max_participants: 20,
      cost: 100 }
  end

  def emojis_in_title
    { title: 'test🐧 2023',
      start: Time.zone.local(2023, 2, 20),
      end: Time.zone.local(2023, 2, 22),
      deadline: Time.zone.local(2023, 1, 1),
      max_participants: 20,
      cost: 100 }
  end

  def umlaute_in_title
    { title: 'testäöüøåß 2023',
      start: Time.zone.local(2023, 2, 20),
      end: Time.zone.local(2023, 2, 22),
      deadline: Time.zone.local(2023, 1, 1),
      max_participants: 20,
      cost: 100,
      mailinglist_slug: 'umlaute23' }
  end

  def long_title
    { title: 'Dampfschifffahrtskapitänsmützenbandakademie 2023',
      start: Time.zone.local(2023, 2, 20),
      end: Time.zone.local(2023, 2, 22),
      deadline: Time.zone.local(2023, 1, 1),
      max_participants: 20,
      cost: 100 }
  end

  test 'create_event' do
    assert_nothing_raised { Event.create!(default_event_hash) }
  end

  test 'emojis are allowed in title' do
    assert_nothing_raised { Event.create!(emojis_in_title) }
  end

  test 'umlauts are allowed in title' do
    assert_nothing_raised { Event.create!(umlaute_in_title) }
  end

  test 'update_event' do
    event = nil
    assert_nothing_raised do
      event = Event.find_by(title: 'Mathematikkonferenz 2002')
      event.cost = 3
      event.max_participants = 43
      event.save!
    end
    event_new = nil
    assert_nothing_raised { event_new = Event.find_by(title: 'Mathematikkonferenz 2002') }
    assert_equal(3, event_new.cost)
    assert_equal(43, event_new.max_participants)
  end

  test 'delete_event' do
    assert_nothing_raised { Event.find_by(title: 'Mathematikkonferenz 2002').destroy! }
  end

  test 'time_ordering' do
    assert_raise(ActiveRecord::RecordInvalid) do
      Event.create!(default_event_hash.merge(start: Time.zone.local(2002, 2, 22), end: Time.zone.local(2002, 2, 20)))
    end
  end

  test 'reference_line_gets_generated_if_missing' do
    event = Event.create!(default_event_hash)
    assert_not_nil(event.reference_line)
  end

  test 'mailinglist_slug_gets_generated_if_missing' do
    event = Event.create!(default_event_hash)
    assert_not_nil(event.mailinglist_slug)
  end

  test 'mailinglist_slug_generated_from_long_title_complains_about_being_too_long' do
    error = assert_raise(ActiveRecord::RecordInvalid) do
      Event.create!(long_title)
    end
    assert_match(/#{Event.human_attribute_name(:mailinglist_slug)} ist zu lang/i, error.message)
  end

  test 'reference_line_generated_from_long_title_complains_about_being_too_long' do
    error = assert_raise(ActiveRecord::RecordInvalid) do
      Event.create!(long_title)
    end
    assert_match(/#{Event.human_attribute_name(:reference_line)} ist zu lang/i, error.message)
  end

  test 'reference_line_generated_from_weird_title_works' do
    event = nil
    assert_nothing_raised do
      event = Event.create!(emojis_in_title)
    end
    assert_equal('test 23', event.reference_line)
  end

  test 'mailinglist_slug_generated_from_weird_title_works' do
    event = nil
    assert_nothing_raised do
      event = Event.create!(emojis_in_title)
    end
    assert_equal('test23', event.mailinglist_slug)
  end

  test 'all event fixtures are valid' do
    Event.find_each do |event|
      assert_predicate event, :valid?, "#{event.title}: #{event.errors.full_messages.join('; ')}"
    end
  end
end
