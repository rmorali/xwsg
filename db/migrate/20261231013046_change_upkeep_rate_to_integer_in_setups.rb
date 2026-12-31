class ChangeUpkeepRateToIntegerInSetups < ActiveRecord::Migration[8.1]
  def up
    change_column :setups, :upkeep_rate, :integer, default: 1, null: false
  end

  def down
    change_column :setups, :upkeep_rate, :decimal, precision: 5, scale: 2, default: 1.0, null: false
  end
end