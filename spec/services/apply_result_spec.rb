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
  end

  context 'blasted units' do
    it 'all of them' do
      @result.update(blasted: 10)
      ApplyResult.new(@result).blast!
      expect(@result.reload.fleet).to be nil
    end
    it 'only one' do
      @result.update(blasted: 1)
      ApplyResult.new(@result).blast!
      expect(@fleet.quantity).to eq(9)
    end
  end

  context 'Fled units' do
    before do
      @destination = create(:planet)
      @route = create(:route, vector_a: planet, vector_b: @destination)
    end
    it 'all of them' do
      @result.update(fled: 10)
      ApplyResult.new(@result).flee!
      expect(@result.reload.fleet).to be nil
      expect(Fleet.last.quantity).to eq(10)
      expect(Fleet.last.planet).to eq(@destination)
    end
    it 'only one' do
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
    it 'best route allied planets' do
      @allied_destination = create(:planet)
      @route = create(:route, vector_a: planet, vector_b: @allied_destination)
      @fleet_c = create(:fleet, quantity: 10, squad: @squad_b, planet: @allied_destination)
      @result.update(fled: 10)
      ApplyResult.new(@result).flee!
      expect(Fleet.last.quantity).to eq(10)
      expect(Fleet.last.squad).to eq(@squad_b)
      expect(Fleet.last.planet).to eq(@allied_destination)
    end
  end

  context 'captured units' do
    it 'all of them' do
      @result.update(captured: 10, captor: @squad_b, blocked: true)
      ApplyResult.new(@result).capture!
      expect(@result.reload.fleet).to be nil
      expect(Fleet.last.quantity).to eq(10)
      expect(Fleet.last.squad).to eq(@squad_b)
      expect(Fleet.last.blocked).to be true
    end
    it 'only one' do
      @result.update(captured: 1, captor: @squad_b)

      original_fleet = @result.fleet

      expect {
        ApplyResult.new(@result).capture!
      }.to change(Fleet, :count).by(1)

      expect(original_fleet.reload.quantity).to eq(9)

      new_fleet = Fleet.where(squad: @squad_b).where.not(id: original_fleet.id).last

      expect(new_fleet.quantity).to eq(1)
      expect(new_fleet.squad).to eq(@squad_b)
    end
  end

  context 'unload carrier' do
    before(:each) do
      @cargo = create(:fleet, quantity: 10, squad: @squad_b, carrier: @fleet_b, planet: planet)
    end
    it 'when totally destroyed' do
      @result.update(blasted: 10)
      ApplyResult.new(@result).blast!
      expect(@cargo.reload.carrier).to_not eq(@fleet_b)
    end
    it 'when fled' do
      @result.update(fled: 1)
      ApplyResult.new(@result).flee!
      expect(@cargo.reload.carrier).to_not eq(@fleet_b)
    end
    it 'when captured' do
      @result.update(captured: 1)
      ApplyResult.new(@result).capture!
      expect(@cargo.reload.carrier).to_not eq(@fleet_b)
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