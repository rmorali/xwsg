require 'rails_helper'

RSpec.describe ArmFleet, type: :service do
  let(:planet) { create(:planet) }
  let(:squad) { create(:squad, credits: 1000) }
  let(:xwing) { create(:unit, type: 'Fighter', armable: true, credits: 100) }
  let(:facility) { create(:unit, type: 'Facility', armable: false) }
  let(:transport) { create(:unit, type: 'LightTransport', armable: true, capacity: 10, groupable: false) }
  let(:trooper) { create(:unit, type: 'Infantry', weight: 2, carriable: true) }
  let(:armament) { create(:unit, type: 'Armament', credits: 50) }

  before(:each) do
    @xwing = create(:fleet, quantity: 10, squad: squad, planet: planet, unit: xwing, ready_in: 0)
  end

  describe '#arm!' do
    it 'does not arm if squad has insufficient credits' do
      squad.update!(credits: 5)

      expect(ArmFleet.new(@xwing, 10, armament).arm!).to be false
      expect(@xwing.reload.quantity).to eq(10)
      expect(@xwing.armament).to be_nil
      expect(squad.reload.credits).to eq(5)
    end

    it 'arms the entire fleet in-place and debits credits when quantity matches total' do
      expect {
        expect(ArmFleet.new(@xwing, 10, armament).arm!).to be true
      }.not_to change(Fleet, :count)

      expect(@xwing.reload.armament).to eq(armament)
      expect(@xwing.quantity).to eq(10)
      expect(squad.reload.credits).to eq(500)
    end

    it 'preserves embarked cargo when arming a transport with loaded units' do
      shuttle = create(:fleet, quantity: 1, squad: squad, planet: planet, unit: transport, ready_in: 0)
      cargo = create(:fleet, quantity: 2, squad: squad, planet: planet, unit: trooper, carrier: shuttle)

      expect(ArmFleet.new(shuttle, 1, armament).arm!).to be true
      expect(shuttle.reload.armament).to eq(armament)
      expect(cargo.reload.carrier).to eq(shuttle)
    end

    it 'arms a fleet partially by splitting into a new armed fleet' do
      expect {
        expect(ArmFleet.new(@xwing, 6, armament).arm!).to be true
      }.to change(Fleet, :count).by(1)

      expect(@xwing.reload.armament).to be_nil
      expect(@xwing.quantity).to eq(4)

      new_armed_fleet = Fleet.where.not(id: @xwing.id).last
      expect(new_armed_fleet.unit).to eq(xwing)
      expect(new_armed_fleet.quantity).to eq(6)
      expect(new_armed_fleet.armament).to eq(armament)
      expect(squad.reload.credits).to eq(700)
    end

    it 'clamps requested quantity to available fleet quantity' do
      expect(ArmFleet.new(@xwing, 25, armament).arm!).to be true

      expect(@xwing.reload.quantity).to eq(10)
      expect(@xwing.armament).to eq(armament)
      expect(squad.reload.credits).to eq(500)
    end

    it 'rejects invalid armaments, non-armable units, blocked or already armed fleets' do
      expect(ArmFleet.new(@xwing, 5, nil).arm!).to be false
      expect(ArmFleet.new(@xwing, 5, facility).arm!).to be false

      non_armable_fleet = create(:fleet, quantity: 1, squad: squad, planet: planet, unit: facility, ready_in: 0)
      expect(ArmFleet.new(non_armable_fleet, 1, armament).arm!).to be false

      @xwing.update!(blocked: true)
      expect(ArmFleet.new(@xwing, 5, armament).arm!).to be false

      @xwing.update!(blocked: false, armament: armament)
      expect(ArmFleet.new(@xwing, 5, armament).arm!).to be false
      expect(squad.reload.credits).to eq(1000)
    end
  end

  describe '#disarm!' do
    it 'removes armament from an active unblocked fleet' do
      @xwing.update!(armament: armament)

      expect(ArmFleet.new(@xwing, 10).disarm!).to be true
      expect(@xwing.reload.armament).to be_nil
    end

    it 'does not disarm when fleet has no armament or is blocked' do
      expect(ArmFleet.new(@xwing, 10).disarm!).to be false

      @xwing.update!(armament: armament, blocked: true)
      expect(ArmFleet.new(@xwing, 10).disarm!).to be false
      expect(@xwing.reload.armament).to eq(armament)
    end
  end
end