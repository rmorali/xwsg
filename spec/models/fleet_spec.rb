require 'rails_helper'

RSpec.describe Fleet, type: :model do
  let(:fleet) { create(:fleet) }
  let(:planet) { create(:planet) }
  let(:squad) { create(:squad) }
  let(:unit) { create(:unit, capacity: 20) }
  let(:setup) { create(:setup) }

  it { is_expected.to belong_to :unit }
  it { is_expected.to belong_to :squad }
  it { is_expected.to belong_to :planet }
  it { is_expected.to belong_to :round }
  it { is_expected.to belong_to(:carrier).optional }
  it { is_expected.to belong_to(:destination).optional }
  it { is_expected.to belong_to(:armament).optional }
  it { is_expected.to have_many :results }

  it 'deletes fleet if empty' do
    @fleet = fleet
    expect(Fleet.all).to_not be_empty
    @fleet.update(quantity: 0)
    expect(Fleet.all).to be_empty
  end

  describe 'validations' do
    it 'prevents creating a Warrior with quantity greater than 1' do
      warrior_unit = create(:unit, type: 'Warrior', groupable: false)
      duplicate_qty_warrior = build(:fleet, unit: warrior_unit, squad: squad, planet: planet, quantity: 2)

      expect(duplicate_qty_warrior).to_not be_valid
      expect(duplicate_qty_warrior.errors[:quantity]).to include('cannot exceed 1 for Warrior units')
    end

    it 'prevents creating more than one active instance of the same Warrior in the same squad' do
      warrior_unit = create(:unit, type: 'Warrior', groupable: false)
      create(:fleet, unit: warrior_unit, squad: squad, planet: planet, quantity: 1)
      second_warrior = build(:fleet, unit: warrior_unit, squad: squad, planet: planet, quantity: 1)

      expect(second_warrior).to_not be_valid
      expect(second_warrior.errors[:unit]).to include('already active in this squad')
    end

    it 'allows the same Warrior unit in different squads' do
      warrior_unit = create(:unit, type: 'Warrior', groupable: false)
      other_squad = create(:squad)
      create(:fleet, unit: warrior_unit, squad: squad, planet: planet, quantity: 1)
      other_squad_warrior = build(:fleet, unit: warrior_unit, squad: other_squad, planet: planet, quantity: 1)

      expect(other_squad_warrior).to be_valid
    end
  end

  context 'scopes' do
    before do
      fleet.unit.producing_time = 1
      fleet.unit.terrain = 'Space'
      fleet.unit.save
      fleet.round = Round.current
      fleet.save
    end

    it 'finds units from specific terrain' do
      expect(Fleet.terrain('Ground')).to_not include(fleet)
      expect(Fleet.terrain('Space')).to include(fleet)
    end

    it 'finds enemy fleets' do
      enemy = create(:squad)
      enemy_fleet = create(:fleet, squad: enemy)
      expect(Fleet.enemy_of(fleet.squad)).to_not include(fleet)
      expect(Fleet.enemy_of(enemy)).to include(fleet)
      expect(Fleet.enemy_of(fleet.squad)).to include(enemy_fleet)
    end

    it 'returns only alive fleets' do
      expect(Fleet.alive).to include(fleet)
    end
  end

  context 'fleet abilities and states' do
    before do
      @setup = setup
      @strike_cruiser = create(:unit, capacity: 20, hyperdrive: 0, free_jump: true, groupable: false)
      @shipyard = create(:unit, type: 'Facility', hyperdrive: 1, free_jump: true, carriable: false, groupable: false)
      @warrior_unit = create(:unit, type: 'Warrior', hyperdrive: 1, free_jump: true, groupable: false)
      @capital_ship = create(:fleet, unit: @strike_cruiser, squad: squad, planet: planet, ready_in: 0)
      @facility = create(:fleet, unit: @shipyard, squad: squad, planet: planet, ready_in: 1)
      @warrior = create(:fleet, unit: @warrior_unit, squad: squad, planet: planet, quantity: 1, ready_in: 0)
      @xwing = create(:fleet, quantity: 10, squad: squad, planet: planet, ready_in: 0)
      @ywing = create(:fleet, quantity: 10, squad: squad, planet: planet, ready_in: 0)
      @bwing = create(:fleet, quantity: 1, squad: squad, planet: planet, ready_in: 0)
      @planet_b = create(:planet)
      Route.create(vector_a: planet, vector_b: @planet_b, distance: 1)
    end

    it 'is describable?' do
      expect(@capital_ship.describable?).to be true
      expect(@facility.describable?).to be true
      @xwing.unit.update(groupable: true)
      expect(@xwing.describable?).to be false
    end

    it 'is movable?' do
      expect(@capital_ship.movable?).to_not be true
      @capital_ship.unit.update(hyperdrive: 1)
      expect(@capital_ship.movable?).to be true

      @capital_ship.update(blocked: true)
      expect(@capital_ship.movable?).to be false

      expect(@facility.movable?).to_not be true
      @facility.update(ready_in: 0)
      expect(@facility.movable?).to be true
    end

    it 'allows warriors with hyperdrive to move independently when not embarked' do
      expect(@warrior.movable?).to be true
      @warrior.update(carrier: @capital_ship)
      expect(@warrior.movable?).to be false
    end

    it 'is in production?' do
      expect(@capital_ship.in_production?).to be false
      expect(@facility.in_production?).to be true
    end

    it 'is moving?' do
      expect(@capital_ship.moving?).to_not be true
      @capital_ship.update(destination: @planet_b)
      expect(@capital_ship.moving?).to be true
    end

    it 'is builder?, armable?, and armory?' do
      expect(@capital_ship.builder?).to_not be true
      @setup.update(builder_unit: 'CapitalShip', minimum_fleet_for_build: 2)
      expect(@capital_ship.builder?).to_not be true
      @setup.update(minimum_fleet_for_build: 1)
      expect(@capital_ship.builder?).to be true

      @facility.update(ready_in: 0)
      expect(@facility.builder?).to be true

      @facility.update(blocked: true)
      expect(@facility.builder?).to be false

      @xwing.unit.update(armable: true)
      expect(@xwing.armable?).to be true
      @xwing.update(blocked: true)
      expect(@xwing.armable?).to be false

      @capital_ship.unit.update(armory: true)
      expect(@capital_ship.armory?).to be true
    end

    it 'is loadable?' do
      expect(@capital_ship.loadable?).to be true
      expect(@xwing.loadable?).to_not be true
    end

    it 'returns its total weight' do
      expect(@capital_ship.weight).to eq(@capital_ship.quantity * @capital_ship.unit.weight)
    end

    it 'returns its total capacity' do
      expect(@capital_ship.capacity).to eq(@capital_ship.quantity * @capital_ship.unit.capacity)
    end

    it 'returns its used capacity' do
      expect(@capital_ship.used_capacity).to eq(@capital_ship.capacity - @capital_ship.available_capacity)
    end

    it 'returns its available capacity' do
      @capital_ship.unit.update(capacity: 20)
      @capital_ship.update(quantity: 2)
      expect(@capital_ship.available_capacity).to eq(40)
      ShipFleet.new(10, @xwing, @capital_ship).embark!
      expect(@capital_ship.available_capacity).to eq(30)

      @capital_ship.update(ready_in: 1)
      expect(@capital_ship.available_capacity).to eq(0)
    end

    it 'finds carriable fleets' do
      expect(@capital_ship.carriables).to contain_exactly(@xwing, @ywing, @bwing)
      @xwing.update(destination: @planet_b)
      expect(@capital_ship.carriables).to_not include(@xwing)
      @bwing.unit.update(weight: 21)
      expect(@capital_ship.carriables).to_not include(@bwing)
      @ywing.unit.update(carriable: false)
      expect(@capital_ship.carriables).to_not include(@ywing)
    end

    it 'returns fleet influence only when not moving or in production' do
      fleet_influence = @capital_ship.quantity * @capital_ship.credits * @capital_ship.influence_ratio
      expect(@capital_ship.influence).to eq(fleet_influence)

      @capital_ship.update(destination: @planet_b)
      expect(@capital_ship.influence).to eq(0)

      @capital_ship.update(destination: nil, ready_in: 1)
      expect(@capital_ship.influence).to eq(0)
    end
  end
end