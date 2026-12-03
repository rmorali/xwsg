require 'rails_helper'

RSpec.describe BuildFleet, type: :service do
  let(:faction) { create(:faction) }
  let(:planet) { create(:planet) }
  let!(:setup) { create(:setup) }

  before do
    @squad = create(:squad, credits: 100, faction: faction)
    shipyard = create(:unit, name: 'Shipyard', type: 'Facility', producing_time: 1)
    @shipyard = create(:fleet, squad: @squad, planet: planet, unit: shipyard, ready_in: 0)
    @tie_fighter = create(:unit, credits: 25, producing_time: 1)
    @escort_carrier = create(:unit, credits: 500, producing_time: 1)
    @instant_trooper = create(:unit, type: 'Infantry', credits: 10, producing_time: 0)
    @round = Round.current

    narrative_double = instance_double(
      GeminiService,
      resolve_combats!: true,
      generate_narrative!: 'Narrativa gerada'
    )
    allow(GeminiService).to receive(:new).and_return(narrative_double)
  end

  describe '#valid?' do
    it 'checks if squad has enough credits without debiting them' do
      expect(BuildFleet.new(1, @tie_fighter, @squad, planet).valid?).to be true
      expect(@squad.reload.credits).to eq(100)

      expect(BuildFleet.new(1, @escort_carrier, @squad, planet).valid?).to be false

      @squad.update!(credits: 1000)
      expect(BuildFleet.new(1, @escort_carrier, @squad, planet).valid?).to be true
    end
  end

  describe '#build!' do
    it 'debits squad resources per built unit and stops when credits run out' do
      expect {
        BuildFleet.new(6, @tie_fighter, @squad, planet).build!
      }.to change { Fleet.where(unit: @tie_fighter).count }.by(4)

      expect(@squad.reload.credits).to eq(0)
    end

    it 'starts producing a unit with expected attributes' do
      BuildFleet.new(1, @tie_fighter, @squad, planet).build!
      built = Fleet.where(unit: @tie_fighter).last

      expect(built).to be_present
      expect(built.squad).to eq(@squad)
      expect(built.planet).to eq(planet)
      expect(built.ready_in).to eq(1)
      expect(built.in_production?).to be true
    end

    it 'finishes production after turn completion' do
      BuildFleet.new(1, @tie_fighter, @squad, planet).build!
      built = Fleet.where(unit: @tie_fighter).last

      expect(built.in_production?).to be true
      GameLogic.new.finished!
      expect(built.reload.in_production?).to be false
    end

    it 'keeps producing units embarked in the facility only when producing_time > 0' do
      BuildFleet.new(1, @tie_fighter, @squad, planet, @shipyard).build!
      built_fighter = Fleet.where(unit: @tie_fighter).last
      expect(@shipyard.cargo).to include(built_fighter)

      BuildFleet.new(1, @instant_trooper, @squad, planet, @shipyard).build!
      built_trooper = Fleet.where(unit: @instant_trooper).last
      expect(built_trooper.carrier).to be_nil
    end

    it 'does not charge extra credits if Warrior uniqueness prevents duplicate creation' do
      warrior = create(:unit, type: 'Warrior', credits: 40, producing_time: 1, groupable: false)

      expect {
        BuildFleet.new(2, warrior, @squad, planet, @shipyard).build!
      }.to change { Fleet.where(unit: warrior, squad: @squad).count }.by(1)

      expect(@squad.reload.credits).to eq(60)
    end
  end
end