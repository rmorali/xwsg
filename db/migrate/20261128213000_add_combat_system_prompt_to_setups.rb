class AddCombatSystemPromptToSetups < ActiveRecord::Migration[8.1]
  def change
    add_column :setups, :combat_system_prompt, :text
  end
end