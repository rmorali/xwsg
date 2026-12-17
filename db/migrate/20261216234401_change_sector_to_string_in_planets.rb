# frozen_string_literal: true

class ChangeSectorToStringInPlanets < ActiveRecord::Migration[8.1]
  def up
    change_column :planets, :sector, :string
  end

  def down
    change_column :planets, :sector, :integer
  end
end