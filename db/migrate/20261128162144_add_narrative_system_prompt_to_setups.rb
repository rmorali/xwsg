class AddNarrativeSystemPromptToSetups < ActiveRecord::Migration[8.1]
  def change
    add_column :setups, :narrative_system_prompt, :text
  end
end
