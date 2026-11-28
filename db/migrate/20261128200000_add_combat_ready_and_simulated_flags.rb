class AddCombatReadyAndSimulatedFlags < ActiveRecord::Migration[8.1]
  def change
    add_column :squads, :combat_ready, :boolean, default: false, null: false
    add_column :rounds, :combat_simulated, :boolean, default: false, null: false
  end
end