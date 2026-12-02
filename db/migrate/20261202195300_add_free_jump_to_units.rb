class AddFreeJumpToUnits < ActiveRecord::Migration[7.0]
  def change
    add_column :units, :free_jump, :boolean, default: false, null: false
  end
end