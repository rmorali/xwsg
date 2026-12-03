require 'rails_helper'

RSpec.describe CreateResult, type: :service do
  let(:planet) { create(:planet) }

  before do
    @squad_a = create(:squad)
    @squad_b = create(:squad)
    @fleet_a = create(:fleet, squad: @squad_a, planet: planet)
    @fleet_b = create(:fleet, squad: @squad_b, planet: planet)
  end

  it 'creates results table only for planets under attack' do
    peaceful_planet = create(:planet)
    peaceful_fleet = create(:fleet, squad: @squad_a, planet: peaceful_planet)

    CreateResult.new.create!

    expect(Result.count).to eq(2)
    expect(Result.find_by(fleet: @fleet_a)).to be_present
    expect(Result.find_by(fleet: @fleet_b)).to be_present
    expect(Result.find_by(fleet: peaceful_fleet)).to be_nil
  end

  it 'copies shield, hull, armament and ready_in from fleet when present' do
    armament = create(:unit, type: 'Armament')
    cap_unit = create(:unit, type: 'CapitalShip', shield: 500, hull: 800)
    damaged_cap = create(:fleet, unit: cap_unit, squad: @squad_a, planet: planet, quantity: 1, shield: 120, hull: 450, level: 2, ready_in: 1, armament: armament)

    CreateResult.new.create!

    result = Result.find_by(fleet: damaged_cap)
    expect(result.shield).to eq(120)
    expect(result.hull).to eq(450)
    expect(result.level).to eq(3)
    expect(result.ready_in).to eq(1)
    expect(result.armament).to eq(armament)
    expect(result.description).to match(/Distancia de ataque:.* [3-7]km/m)
    expect(result.description).to include('Iniciativa de ataque:')
  end

  it 'falls back to unit base shield and hull when fleet values are nil' do
    warrior_unit = create(:unit, type: 'Warrior', shield: 50, hull: 120)
    warrior_fleet = create(:fleet, unit: warrior_unit, squad: @squad_a, planet: planet, quantity: 1, shield: nil, hull: nil, level: nil)

    CreateResult.new.create!

    result = Result.find_by(fleet: warrior_fleet)
    expect(result.shield).to eq(50)
    expect(result.hull).to eq(120)
    expect(result.level).to eq(1)
  end

  it 'links carrier result even when embarked cargo fleet was created before the carrier' do
    fighter_unit = create(:unit, type: 'Fighter', carriable: true)
    carrier_unit = create(:unit, type: 'CapitalShip', capacity: 100)

    embarked_fleet = create(:fleet, unit: fighter_unit, squad: @squad_a, planet: planet, quantity: 4)
    carrier_fleet  = create(:fleet, unit: carrier_unit, squad: @squad_a, planet: planet, quantity: 1)
    embarked_fleet.update!(carrier: carrier_fleet)

    CreateResult.new.create!

    embarked_result = Result.find_by(fleet: embarked_fleet)
    carrier_result  = Result.find_by(fleet: carrier_fleet)

    expect(carrier_result).to be_present
    expect(embarked_result.carrier).to eq(carrier_result)
  end
end