require 'rails_helper'

RSpec.describe UpdateFleet, type: :service do
  let(:unit) { create(:unit, hyperdrive: 1, free_jump: true) }
  let(:faction) { create(:faction) }

  before do
    @empire = create(:squad)
    @rebel = create(:squad)
    @round = Round.current
    @origin = create(:planet)
  end

  context 'moving fleets' do
    before do
      @destination = create(:planet)
      Route.create(vector_a: @origin, vector_b: @destination, distance: 1)
      @xwing = create(:fleet, quantity: 10, unit: unit, squad: @rebel, planet: @origin, round: Round.current, ready_in: 0)
      MoveFleet.new(@xwing, 10, @destination).order!
    end

    it 'updates travelling situation and arrives at destination' do
      expect(@xwing.reload.planet).to eq(@origin)
      expect(@xwing.arrives_in).to eq(1)

      UpdateFleet.new.move!

      expect(@xwing.reload.arrives_in).to be_nil
      expect(@xwing.destination).to be_nil
      expect(@xwing.planet).to eq(@destination)
    end

    it 'also updates carried cargo location upon arrival' do
      cargo_unit = create(:unit, type: 'Infantry', carriable: true)
      cargo = create(:fleet, quantity: 4, unit: cargo_unit, squad: @rebel, planet: @origin, carrier: @xwing, destination: @destination, arrives_in: 1)

      UpdateFleet.new.move!

      expect(cargo.reload.planet).to eq(@destination)
      expect(cargo.destination).to be_nil
      expect(cargo.arrives_in).to be_nil
      expect(cargo.carrier).to eq(@xwing)
    end
  end

  context 'producing and building fleets' do
    before do
      faction.save!
      @squad = create(:squad, credits: 1000, faction: faction)
      @shipyard = create(:unit, type: 'Facility', producing_time: 2, credits: 1)
    end

    it 'decrements ready_in each turn until production finishes' do
      BuildFleet.new(1, @shipyard, @squad, @origin).build!
      built_fleet = @origin.fleets.first

      expect(built_fleet.in_production?).to be true
      expect(built_fleet.ready_in).to eq(2)

      UpdateFleet.new.build!
      expect(built_fleet.reload.in_production?).to be true
      expect(built_fleet.ready_in).to eq(1)

      UpdateFleet.new.build!
      expect(built_fleet.reload.in_production?).to be false
      expect(built_fleet.ready_in).to be_nil
    end

    it 'normalizes fleets with ready_in: 0 to nil without turning negative' do
      ready_fleet = create(:fleet, squad: @squad, planet: @origin, ready_in: 0)

      UpdateFleet.new.build!

      expect(ready_fleet.reload.ready_in).to be_nil
      expect(ready_fleet.in_production?).to be false
    end
  end
end