class AddManualCombatsEnabledToSetups < ActiveRecord::Migration[8.1]
  def change
    add_column :setups, :manual_combats_enabled, :boolean
  end
end
