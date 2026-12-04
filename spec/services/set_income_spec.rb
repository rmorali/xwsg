require 'rails_helper'

RSpec.describe SetIncome, type: :service do
  let!(:setup) { create(:setup, minimum_fleet_for_dominate: 100, planet_income_ratio: 10) }
  let(:squad) { create(:squad) }
  let(:enemy_squad) { create(:squad) }
  let(:planet_a) { create(:planet, credits: 50) } # income = 50 * 10 = 500
  let(:planet_b) { create(:planet, credits: 30) } # income = 30 * 10 = 300

  describe '#current' do
    it 'returns 0 when the squad has no fleets on the planet' do
      create(:fleet, squad: enemy_squad, planet: planet_a, quantity: 5)

      expect(SetIncome.new(squad, planet_a).current).to eq(0)
    end

    it 'returns proportional income when squad influence is below minimum_fleet_for_dominate' do
      unit = create(:unit, influence_ratio: 10, credits: 100)
      # influência = 4 * 100 * 10 = 4000 -> limitada a 100 no exemplo abaixo se setup for 100;
      # com credits: 1, influência = 4 * 1 * 10 = 40 -> 40% de 500 = 200
      unit.update!(credits: 1)
      create(:fleet, squad: squad, planet: planet_a, unit: unit, quantity: 4, ready_in: 0)

      expect(SetIncome.new(squad, planet_a).current).to eq(200)
    end

    it 'caps squad influence at minimum_fleet_for_dominate (100% of planet income)' do
      unit = create(:unit, influence_ratio: 20, credits: 1)
      # influência = 10 * 1 * 20 = 200 (limitada a 100) -> 100% de 500 = 500
      create(:fleet, squad: squad, planet: planet_a, unit: unit, quantity: 10, ready_in: 0)

      expect(SetIncome.new(squad, planet_a).current).to eq(500)
    end

    it 'returns 0 influence and income for blocked fleets' do
      unit = create(:unit, influence_ratio: 20, credits: 10)
      create(:fleet, squad: squad, planet: planet_a, unit: unit, quantity: 5, ready_in: 0, blocked: true)

      expect(SetIncome.new(squad, planet_a).current).to eq(0)
    end
  end

  describe '#total' do
    it 'sums income across all planets seen by the squad without failing on planets without allied fleets' do
      unit = create(:unit, influence_ratio: 25, credits: 1)
      # planet_a: 2 * 1 * 25 = 50 -> 50% de 500 = 250
      create(:fleet, squad: squad, planet: planet_a, unit: unit, quantity: 2, ready_in: 0)
      # planet_b: 4 * 1 * 25 = 100 -> 100% de 300 = 300
      create(:fleet, squad: squad, planet: planet_b, unit: unit, quantity: 4, ready_in: 0)

      # planet_c conectado por rota (visível por seen_by), mas sem frotas do squad -> deve somar 0
      planet_c = create(:planet, credits: 40)
      create(:route, vector_a: planet_a, vector_b: planet_c)

      expect(SetIncome.new(squad, planet_a).total).to eq(550)
    end
  end
end