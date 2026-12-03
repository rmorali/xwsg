require 'rails_helper'

RSpec.describe ApplyResult, type: :service do
  let(:planet) { create(:planet) }

  before(:each) do
    @squad_a = create(:squad)
    @squad_b = create(:squad)
    @fleet_a = create(:fleet, quantity: 10, squad: @squad_a, planet: planet)
    @fleet_b = create(:fleet, quantity: 10, squad: @squad_b, planet: planet)
    CreateResult.new.create!
    @result = Result.last
    @fleet = @result.fleet
    @other_squad = @fleet.squad == @squad_a ? @squad_b : @squad_a
  end

  context 'blasted units' do
    it 'destroys all units when blasted equals quantity' do
      @result.update(blasted: 10)
      ApplyResult.new(@result).blast!
      expect(@result.reload.fleet).to be_nil
    end

    it 'reduces fleet quantity when partially blasted' do
      @result.update(blasted: 1)
      ApplyResult.new(@result).blast!
      expect(@fleet.reload.quantity).to eq(9)
    end
  end

  context 'Fled units' do
    before do
      @fleet.unit.update!(hyperdrive: 1, free_jump: true)
      @destination = create(:planet)
      @route = create(:route, vector_a: planet, vector_b: @destination)
    end

    it 'moves the entire fleet when all units flee' do
      @result.update(fled: 10)
      ApplyResult.new(@result).flee!

      expect(@fleet.reload.quantity).to eq(10)
      expect(@fleet.planet).to eq(@destination)
    end

    it 'splits the fleet when only part of the units flee' do
      @result.update(fled: 1)
      original_fleet = @result.fleet

      expect {
        ApplyResult.new(@result).flee!
      }.to change(Fleet, :count).by(1)

      expect(original_fleet.reload.quantity).to eq(9)

      new_fleet = Fleet.where(planet: @destination).last
      expect(new_fleet.quantity).to eq(1)
      expect(new_fleet.planet).to eq(@destination)
    end

    it 'prefers allied planets that are not under attack' do
      @allied_destination = create(:planet)
      create(:route, vector_a: planet, vector_b: @allied_destination)
      create(:fleet, quantity: 10, squad: @fleet.squad, planet: @allied_destination)

      @result.update(fled: 10)
      ApplyResult.new(@result).flee!

      expect(@fleet.reload.quantity).to eq(10)
      expect(@fleet.squad).to eq(@result.squad)
      expect(@fleet.planet).to eq(@allied_destination)
    end

    it 'ignores flee and resets fled to 0 in apply! when unit is not movable' do
      @fleet.unit.update!(hyperdrive: 0)
      @result.update!(quantity: 10, blasted: 2, fled: 4, captured: 0)

      ApplyResult.new(@result).apply!

      expect(@result.reload.fled).to eq(0)
      expect(@result.final_quantity).to eq(8)
      expect(@fleet.reload.planet).to eq(planet)
      expect(@fleet.quantity).to eq(8)
    end
  end

  context 'captured units' do
    it 'transfers the entire fleet to captor and marks it blocked' do
      @result.update(captured: 10, captor: @other_squad, blocked: true)
      applier = ApplyResult.new(@result)
      applier.capture!

      expect(@fleet.reload.quantity).to eq(10)
      expect(@fleet.squad).to eq(@other_squad)
      expect(@fleet.blocked).to be true
      expect(applier.captured_fleet_ids).to include(@fleet.id)
    end

    it 'splits the fleet when only part of the units are captured' do
      @result.update(captured: 1, captor: @other_squad)
      original_fleet = @result.fleet

      expect {
        ApplyResult.new(@result).capture!
      }.to change(Fleet, :count).by(1)

      expect(original_fleet.reload.quantity).to eq(9)

      new_fleet = Fleet.where(squad: @other_squad).where.not(id: original_fleet.id).last
      expect(new_fleet.quantity).to eq(1)
      expect(new_fleet.squad).to eq(@other_squad)
      expect(new_fleet.blocked).to be true
    end
  end

  context 'carrier cargo handling' do
    before(:each) do
      @ready_cargo = create(:fleet, quantity: 5, squad: @fleet.squad, carrier: @fleet, planet: planet, ready_in: 0)
      @building_cargo = create(:fleet, quantity: 1, squad: @fleet.squad, carrier: @fleet, planet: planet, ready_in: 2)
    end

    it 'unloads ready cargo and destroys in-production cargo when carrier is totally destroyed' do
      @result.update(blasted: 10)
      ApplyResult.new(@result).blast!

      expect(@ready_cargo.reload.carrier).to be_nil
      expect(Fleet.find_by(id: @building_cargo.id)).to be_nil
    end

    it 'unloads cargo when carrier flees' do
      @fleet.unit.update!(hyperdrive: 1, free_jump: true)
      destination = create(:planet)
      create(:route, vector_a: planet, vector_b: destination)

      @result.update(fled: 1)
      ApplyResult.new(@result).flee!

      expect(@ready_cargo.reload.carrier).to be_nil
      expect(@building_cargo.reload.carrier).to be_nil
    end

    it 'unloads ready cargo and transfers in-production cargo to captor when carrier is captured' do
      @result.update(captured: 10, captor: @other_squad)
      applier = ApplyResult.new(@result)
      applier.capture!

      expect(@ready_cargo.reload.carrier).to be_nil
      expect(@ready_cargo.squad).not_to eq(@other_squad)

      expect(@building_cargo.reload.squad).to eq(@other_squad)
      expect(@building_cargo.blocked).to be true
      expect(@building_cargo.carrier).to eq(@fleet)
      expect(applier.captured_fleet_ids).to include(@fleet.id, @building_cargo.id)
    end
  end

  context 'syncing shield, hull and blocked state' do
    before do
      @fleet.unit.update!(groupable: false)
    end

    it 'persists partial shield and hull damage back to surviving non-groupable fleet' do
      @fleet.update!(quantity: 1, shield: 400, hull: 600)
      @result.update!(quantity: 1, shield: 150, hull: 480, blasted: 0)

      ApplyResult.new(@result).apply!

      expect(@fleet.reload.shield).to eq(150)
      expect(@fleet.hull).to eq(480)
      expect(@fleet.quantity).to eq(1)
    end

    it 'persists blocked state onto the fleet' do
      @fleet.update!(quantity: 1, blocked: false)
      @result.update!(quantity: 1, blocked: true, blasted: 0)

      ApplyResult.new(@result).apply!

      expect(@fleet.reload.blocked).to be true
    end

    it 'allows shield to drop to zero without destroying the fleet' do
      @fleet.update!(quantity: 1, shield: 200, hull: 300)
      @result.update!(quantity: 1, shield: 0, hull: 290, blasted: 0)

      ApplyResult.new(@result).apply!

      expect(@fleet.reload.shield).to eq(0)
      expect(@fleet.hull).to eq(290)
    end

    it 'does not overwrite fleet shield or hull when result values are nil' do
      @fleet.update!(quantity: 1, shield: 250, hull: 500)
      @result.update!(quantity: 1, shield: nil, hull: nil, blasted: 0)

      ApplyResult.new(@result).apply!

      expect(@fleet.reload.shield).to eq(250)
      expect(@fleet.hull).to eq(500)
    end

    it 'ignores shield and hull changes for groupable units' do
      @fleet.unit.update!(groupable: true)
      @fleet.update!(quantity: 5, shield: 50, hull: 20)
      @result.update!(quantity: 5, shield: 10, hull: 5, blasted: 1)

      ApplyResult.new(@result).apply!

      expect(@fleet.reload.quantity).to eq(4)
      expect(@fleet.shield).to eq(50)
      expect(@fleet.hull).to eq(20)
    end
  end
end