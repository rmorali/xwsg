class AddManualCombatsEnabledToSetups < ActiveRecord::Migration[8.1]
  def change
    add_column :setups, :manual_combats_enabled, :boolean, default: true, null: false
  end
end