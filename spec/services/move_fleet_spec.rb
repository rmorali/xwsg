require 'rails_helper'

RSpec.describe MoveFleet, type: :service do
  let(:unit) { create(:unit, hyperdrive: 1, free_jump: true) }
  let(:squad) { create(:squad) }
  let(:planet) { create(:planet) }

  context 'movement' do
    before(:each) do
      @origin = planet
      @destination = create(:planet)
      Route.create(vector_a: @origin, vector_b: @destination, distance: 1)
      @fleet = create(:fleet, quantity: 10, unit: unit, squad: squad, planet: @origin, round: Round.current, ready_in: 0)
    end

    it 'orders a fleet to move' do
      MoveFleet.new(@fleet, 10, @destination).order!
      expect(@fleet.reload.destination).to eq(@destination)
    end

    it 'calculates the time to travel' do
      MoveFleet.new(@fleet, 10, @destination).order!
      expect(@fleet.reload.arrives_in).to eq(1)
    end

    it 'takes its cargo with it' do
      cargo_fleet = create(:fleet, quantity: 2, squad: squad, planet: @origin, carrier: @fleet)
      expect(@fleet.cargo).to include(cargo_fleet)

      MoveFleet.new(@fleet, 10, @destination).order!

      expect(cargo_fleet.reload.destination).to eq(@destination)
      expect(cargo_fleet.arrives_in).to eq(1)
    end

    it 'splits a fleet in a partial movement' do
      expect {
        MoveFleet.new(@fleet, 6, @destination).order!
      }.to change(Fleet, :count).by(1)

      @fleet.reload
      expect(@fleet.quantity).to eq(6)
      expect(@fleet.destination).to eq(@destination)

      left_behind_fleet = Fleet.where.not(id: @fleet.id).last
      expect(left_behind_fleet.quantity).to eq(4)
      expect(left_behind_fleet.destination).to_not eq(@destination)
    end

    it 'unloads cargo in a partial movement' do
      cargo_fleet = create(:fleet, quantity: 2, squad: squad, planet: @origin, carrier: @fleet)
      expect(@fleet.cargo).to include(cargo_fleet)

      MoveFleet.new(@fleet, 6, @destination).order!

      expect(@fleet.reload.cargo).to_not include(cargo_fleet)
      expect(cargo_fleet.reload.carrier).to be_nil
    end

    it 'cancels movement orders without unloading carried fleets' do
      cargo_fleet = create(:fleet, quantity: 2, squad: squad, planet: @origin, carrier: @fleet)

      MoveFleet.new(@fleet, 10, @destination).order!
      expect(@fleet.reload.destination).to eq(@destination)
      expect(cargo_fleet.reload.destination).to eq(@destination)

      MoveFleet.new(@fleet, 0, @destination).order!
      expect(@fleet.reload.destination).to be_nil
      expect(@fleet.arrives_in).to be_nil
      expect(cargo_fleet.reload.destination).to be_nil
      expect(cargo_fleet.arrives_in).to be_nil
      expect(cargo_fleet.carrier).to eq(@fleet)
    end

    it 'does not cancel movement if fleet is blocked' do
      MoveFleet.new(@fleet, 10, @destination).order!
      @fleet.update!(blocked: true)

      MoveFleet.new(@fleet, 0, @destination).order!

      expect(@fleet.reload.destination).to eq(@destination)
    end

    it 'does not move when destination is out of range or unit lacks free_jump to neutral planet' do
      isolated_planet = create(:planet)
      MoveFleet.new(@fleet, 10, isolated_planet).order!
      expect(@fleet.reload.destination).to be_nil

      restricted_unit = create(:unit, hyperdrive: 1, free_jump: false)
      restricted_fleet = create(:fleet, quantity: 4, unit: restricted_unit, squad: squad, planet: @origin, ready_in: 0)

      MoveFleet.new(restricted_fleet, 4, @destination).order!
      expect(restricted_fleet.reload.destination).to be_nil

      create(:fleet, squad: squad, planet: @destination)
      MoveFleet.new(restricted_fleet, 4, @destination).order!
      expect(restricted_fleet.reload.destination).to eq(@destination)
    end
  end
end