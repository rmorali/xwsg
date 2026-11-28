class AddBlockedToFleets < ActiveRecord::Migration[8.1]
  def change
    add_column :fleets, :blocked, :boolean, default: false, null: false
  end
end