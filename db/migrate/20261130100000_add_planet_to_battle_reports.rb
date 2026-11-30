class AddPlanetToBattleReports < ActiveRecord::Migration[8.1]
  def change
    add_reference :battle_reports, :planet, null: true, foreign_key: true
    add_index :battle_reports, %i[round_id squad_id planet_id],
              unique: true,
              name: 'index_battle_reports_on_round_squad_planet'
  end
end