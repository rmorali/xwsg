class AddInfluenceRatiosToSetups < ActiveRecord::Migration[8.1]
  def change
    add_column :setups, :influence_ratios, :json, default: {}, null: false
  end
end