class AddPersonArchived < ActiveRecord::Migration[6.1]
  def change
    add_column :people, :archived_at, :datetime
  end
end
