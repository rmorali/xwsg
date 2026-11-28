require 'rails_helper'

RSpec.describe GameLogic, type: :service do
  let(:unit) { create(:unit) }
  let!(:setup) { create(:setup) }
  let(:faction) { create(:faction) }
  let(:planet) { create(:planet) }

  before do
    Faction.create([
                     { name: 'Empire' },
                     { name: 'Rebel' },
                     { name: 'Mercenary' }
                   ])
    @empire = create(:squad, faction: Faction.first)
    @rebel = create(:squad, faction: Faction.second)
    @round = Round.current

    narrative_double = instance_double(GeminiService, generate_narrative!: 'Narrativa gerada', generate!: 'Narrativa gerada')
    allow(GeminiService).to receive(:new).and_return(narrative_double)
  end

  context 'all squads ready' do
    before do
      @empire.ready!
    end

    it 'starts another phase' do
      GameLogic.new.check_state!
      expect(@round.strategy?).to be true
      @rebel.ready!
      GameLogic.new.check_state!
      expect(@round.reload.space_combat?).to be true
    end

    it 'turns back their states' do
      @rebel.ready!
      GameLogic.new.check_state!
      expect(@rebel.reload.ready?).to_not eq(true)
      expect(@empire.reload.ready?).to_not eq(true)
    end
  end

  context 'check phases' do
    it 'executes logics accordingly to the round phase' do
      game = GameLogic.new
      allow(game).to receive(:strategy!)
      allow(game).to receive(:space_combat!)
      allow(game).to receive(:finished!)

      @round.update!(phase: 'strategy')
      game.check_phase!
      expect(game).to have_received(:strategy!)

      @round.update!(phase: 'space_combat')
      game.check_phase!
      expect(game).to have_received(:space_combat!)

      @round.update!(phase: 'finished')
      game.check_phase!
      expect(game).to have_received(:finished!)
    end
  end

  context 'new game' do
    before do
      @setup = setup
      all = %w[Empire Rebel Mercenary]
      @facility     = create(:unit, type: 'Facility', credits: 1200, factions: all)
      @capital_ship = create(:unit, type: 'CapitalShip', credits: 600, factions: all)
      @fighter      = create(:unit, type: 'Fighter', credits: 100, factions: all)
      5.times { create(:planet, credits: 0) }
    end

    it 'sets initial credits for squads' do
      game = GameLogic.new
      game.set_initial(@empire)
      expect(@empire.reload.credits).to eq(setup.initial_credits)
    end

    it 'sets income for planets' do
      expect(Planet.pluck(:credits)).to all(eq(0))

      GameLogic.new.new_game!

      todas_as_rendas = Planet.pluck(:credits)
      expect(todas_as_rendas).to all(be > 0)
      expect(todas_as_rendas).not_to include(0)
    end

    it 'populates random planets for squads' do
      GameLogic.new.new_game!
      expect(@empire.reload.fleets).to_not be_empty
      expect(@empire.reload.fleets.any? { |fleet| fleet.type == 'Facility' }).to be true
      expect(@empire.reload.fleets.any? { |fleet| fleet.type == 'CapitalShip' }).to be true
      expect(@empire.reload.fleets.any? { |fleet| fleet.type == 'Fighter' }).to be true
    end

    it 'debits squads credits to populate planets' do
      GameLogic.new.new_game!
      expect(@empire.reload.credits).to be < setup.initial_credits
    end
  end

  context 'space combat phase' do
    before do
      @squad_a = create(:squad)
      @squad_b = create(:squad)
      @fleet_a = create(:fleet, squad: @squad_a, planet: planet)
      @fleet_b = create(:fleet, squad: @squad_b, planet: planet)
    end

    it 'creates result table for combats' do
      expect(Result.all.count).to eq(0)
      GameLogic.new.space_combat!
      expect(Result.all.count).to be > 0
    end

    it 'triggers GeminiService when finishing the combat turn' do
      narrative_double = instance_double(GeminiService, generate_narrative!: 'Crônica do Turno')
      expect(GeminiService).to receive(:new).with(@round).and_return(narrative_double)
      expect(narrative_double).to receive(:generate_narrative!)

      GameLogic.new.finished!
    end

    it 'unlocks fleets blocked in the previous round and applies new blocks from current results' do
      old_blocked_fleet = create(:fleet, squad: @squad_a, planet: planet, blocked: true)
      facility_unit = create(:unit, type: 'Facility')
      target_facility = create(:fleet, unit: facility_unit, squad: @squad_b, planet: planet, blocked: false)

      GameLogic.new.space_combat!

      result = Result.find_by(round: @round, fleet: target_facility)
      result.update!(blocked: true, blasted: 0)

      GameLogic.new.finished!

      expect(old_blocked_fleet.reload.blocked).to be false
      expect(target_facility.reload.blocked).to be true
    end

    it 'persists updated shield and hull on surviving fleets when finishing combat' do
      cap_unit = create(:unit, type: 'CapitalShip', shield: 500, hull: 800)
      capital_fleet = create(:fleet, unit: cap_unit, squad: @squad_a, planet: planet, quantity: 1, shield: 500, hull: 800)

      GameLogic.new.space_combat!

      result = Result.find_by(round: @round, fleet: capital_fleet)
      result.update!(shield: 180, hull: 620, blasted: 0)

      GameLogic.new.finished!

      expect(capital_fleet.reload.shield).to eq(180)
      expect(capital_fleet.hull).to eq(620)
    end
  end
end