require 'test_helper'

class PersonTest < ActiveSupport::TestCase
  def default_person_hash
    { first_name: 'Test', last_name: 'User',
      account_name: 'TestUser', birthday: Time.zone.local(2000, 1, 1),
      email_address: 'testuser@email.de', active: true,
      gender: :male,	password: 'secret', password_confirmation: 'secret' }
  end

  test 'create person' do
    assert_nothing_raised { Person.create!(default_person_hash) }
  end

  test 'unique account_name' do
    assert_nothing_raised do
      Person.create!(default_person_hash.merge({ account_name: 'Blub' }))
    end
    assert_raise(ActiveRecord::RecordInvalid) do
      Person.create!(default_person_hash.merge({ account_name: 'Blub' }))
    end
  end

  test 'empty password allowed' do
    assert_nothing_raised do
      Person.create!(default_person_hash.merge({ password: '', password_confirmation: '' }))
    end
  end

  test 'password required' do
    assert_raise(ActiveRecord::RecordInvalid) do
      Person.create!(default_person_hash.merge({ password: 'X', password_confirmation: 'X' }))
    end
    assert_raise(ActiveRecord::RecordInvalid) do
      Person.create!(default_person_hash.merge({ password: 'Kaenguruh', password_confirmation: 'Kaenguru' }))
    end
    assert_nothing_raised do
      Person.create!(default_person_hash.merge({ password: 'Kaenguruh', password_confirmation: 'Kaenguruh' }))
    end
  end

  test 'profile changes are copied to registrations of upcoming events' do
    upcoming = registrations(:registration_akademie2027_heino)
    running = registrations(:Netzmeistertreffen_heino)
    upcoming.update!(railway_discount: 'Manuell')
    running.update!(railway_discount: 'Manuell')

    # railway_discount wird nicht geändert und darf nicht überschrieben werden
    people(:heino).update!(railway_station: 'Neu', meal_preference: 'Neu')

    upcoming.reload
    assert_equal 'Neu', upcoming.station_arrival
    assert_equal 'Neu', upcoming.station_departure
    assert_equal 'Manuell', upcoming.railway_discount
    assert_equal 'Neu', upcoming.meal_preference

    running.reload
    assert_not_equal 'Neu', running.station_arrival
    assert_equal 'Neu', running.station_departure
    assert_equal 'Manuell', running.railway_discount
    assert_not_equal 'Neu', running.meal_preference

    past = registrations(:registration_akademie2026_heino)
    assert_not_equal 'Neu', past.station_arrival
    assert_not_equal 'Neu', past.station_departure
    assert_not_equal 'Neu', past.railway_discount
    assert_not_equal 'Neu', past.meal_preference

    other = registrations(:registration_akademie2027_tim)
    assert_not_equal 'Neu', other.station_arrival
    assert_not_equal 'Neu', other.station_departure
    assert_not_equal 'Neu', other.railway_discount
    assert_not_equal 'Neu', other.meal_preference
  end
end
