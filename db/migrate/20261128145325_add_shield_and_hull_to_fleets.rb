class AddShieldAndHullToFleets < ActiveRecord::Migration[8.1]
  def change
    add_column :fleets, :shield, :integer
    add_column :fleets, :hull, :integer
  end
end
