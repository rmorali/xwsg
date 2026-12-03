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

    narrative_double = instance_double(
      GeminiService,
      resolve_combats!: true,
      generate_narrative!: 'Narrativa gerada',
      generate!: 'Narrativa gerada'
    )
    allow(GeminiService).to receive(:new).and_return(narrative_double)
  end

  context 'all squads ready' do
    before do
      @empire.ready!
    end

    it 'starts another phase (and enters space_combat when there is conflict)' do
      other_planet = create(:planet)
      create(:fleet, squad: @empire, planet: other_planet)
      create(:fleet, squad: @rebel, planet: other_planet)

      GameLogic.new.check_state!
      expect(@round.strategy?).to be true
      @rebel.ready!
      GameLogic.new.check_state!
      expect(@round.reload.space_combat?).to be true
    end

    it 'skips space_combat automatically when no planets are in conflict' do
      planet_a = create(:planet)
      planet_b = create(:planet)
      create(:fleet, squad: @empire, planet: planet_a)
      create(:fleet, squad: @rebel, planet: planet_b)

      GameLogic.new.check_state!
      expect(@round.strategy?).to be true
      @rebel.ready!
      GameLogic.new.check_state!

      expect(@round.reload.space_combat?).to be false
      expect(Result.where(round: @round)).to be_empty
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

    it 'creates result table for combats, generates AI strategies and sets AI readiness' do
      ai_squad = create(:squad, ai: true, ai_level: 3, ready: false, combat_ready: false)
      @round.update!(combat_simulated: true)

      expect(AiFleet).to receive(:generate_combat_strategies!).with(@round)
      expect(Result.all.count).to eq(0)

      GameLogic.new.space_combat!

      expect(Result.all.count).to be > 0
      expect(@round.reload.combat_simulated?).to be false
      expect(@squad_a.reload.combat_ready?).to be false
      expect(ai_squad.reload.ready?).to be true
      expect(ai_squad.combat_ready?).to be true
    end

    it 'disembarks warriors and space units on conflicted planets while keeping ground and in-production units embarked' do
      carrier_unit  = create(:unit, type: 'CapitalShip', capacity: 30, groupable: false)
      warrior_unit  = create(:unit, type: 'Warrior', terrain: 'Ground', groupable: false, carriable: true)
      fighter_unit  = create(:unit, type: 'Fighter', terrain: 'Space', carriable: true)
      infantry_unit = create(:unit, type: 'Infantry', terrain: 'Ground', carriable: true)

      carrier   = create(:fleet, unit: carrier_unit, squad: @squad_a, planet: planet, quantity: 1, ready_in: 0)
      warrior   = create(:fleet, unit: warrior_unit, squad: @squad_a, planet: planet, carrier: carrier, quantity: 1, ready_in: 0)
      fighter   = create(:fleet, unit: fighter_unit, squad: @squad_a, planet: planet, carrier: carrier, quantity: 4, ready_in: 0)
      infantry  = create(:fleet, unit: infantry_unit, squad: @squad_a, planet: planet, carrier: carrier, quantity: 5, ready_in: 0)
      building  = create(:fleet, unit: fighter_unit, squad: @squad_a, planet: planet, carrier: carrier, quantity: 2, ready_in: 2)

      GameLogic.new.space_combat!

      expect(warrior.reload.carrier_id).to be_nil
      expect(fighter.reload.carrier_id).to be_nil
      expect(infantry.reload.carrier_id).to eq(carrier.id)
      expect(building.reload.carrier_id).to eq(carrier.id)
    end

    it 'skips space combat and runs finished! routines when no planets are in conflict' do
      @fleet_b.update!(planet: create(:planet))
      cap_unit = create(:unit, type: 'CapitalShip', groupable: false, shield: 500, hull: 800)
      damaged_cap = create(:fleet, unit: cap_unit, squad: @squad_a, planet: planet, quantity: 1, shield: 200, hull: 800)

      narrative_double = instance_double(GeminiService, resolve_combats!: true, generate_narrative!: 'Crônica sem combates')
      expect(GeminiService).to receive(:new).with(@round).and_return(narrative_double)
      expect(narrative_double).to receive(:generate_narrative!)

      @round.update!(phase: 'space_combat')
      GameLogic.new.space_combat!

      expect(Result.where(round: @round)).to be_empty
      expect(@round.reload.space_combat?).to be false
      expect(damaged_cap.reload.shield).to eq(300)
    end

    it 'triggers GeminiService when finishing the combat turn' do
      narrative_double = instance_double(GeminiService, resolve_combats!: true, generate_narrative!: 'Crônica do Turno')
      expect(GeminiService).to receive(:new).with(@round).and_return(narrative_double)
      expect(narrative_double).to receive(:resolve_combats!)
      expect(narrative_double).to receive(:generate_narrative!)

      GameLogic.new.finished!
    end

    it 'skips GeminiService#resolve_combats! when combat was already simulated' do
      @round.update!(combat_simulated: true)
      narrative_double = instance_double(GeminiService, resolve_combats!: true, generate_narrative!: 'Crônica do Turno')
      expect(GeminiService).to receive(:new).with(@round).and_return(narrative_double)
      expect(narrative_double).not_to receive(:resolve_combats!)
      expect(narrative_double).to receive(:generate_narrative!)

      GameLogic.new.finished!
    end

    it 'unlocks fleets blocked in the previous round and keeps newly blocked or captured fleets blocked' do
      old_blocked_fleet = create(:fleet, squad: @squad_a, planet: planet, blocked: true)
      facility_unit = create(:unit, type: 'Facility', groupable: false)
      target_facility = create(:fleet, unit: facility_unit, squad: @squad_b, planet: planet, blocked: false)
      captured_facility = create(:fleet, unit: facility_unit, squad: @squad_b, planet: planet, blocked: false)

      GameLogic.new.space_combat!

      result_blocked = Result.find_by(round: @round, fleet: target_facility)
      result_blocked.update!(blocked: true, blasted: 0)

      result_captured = Result.find_by(round: @round, fleet: captured_facility)
      result_captured.update!(captured: 1, captor: @squad_a, blasted: 0)

      GameLogic.new.finished!

      expect(old_blocked_fleet.reload.blocked).to be false
      expect(target_facility.reload.blocked).to be true
      expect(captured_facility.reload.blocked).to be true
      expect(captured_facility.squad).to eq(@squad_a)
    end

    it 'applies shield/hull damage on non-groupable units and recovers 20% of shield first at turn end' do
      cap_unit = create(:unit, type: 'CapitalShip', groupable: false, shield: 500, hull: 800)
      capital_fleet = create(:fleet, unit: cap_unit, squad: @squad_a, planet: planet, quantity: 1, shield: 500, hull: 800)

      GameLogic.new.space_combat!

      result = Result.find_by(round: @round, fleet: capital_fleet)
      result.update!(shield: 180, hull: 620, blasted: 0)

      GameLogic.new.finished!

      expect(capital_fleet.reload.shield).to eq(280)
      expect(capital_fleet.hull).to eq(620)
    end

    it 'recovers 20% of hull once shield is at maximum' do
      cap_unit = create(:unit, type: 'CapitalShip', groupable: false, shield: 500, hull: 800)
      capital_fleet = create(:fleet, unit: cap_unit, squad: @squad_a, planet: planet, quantity: 1, shield: 500, hull: 800)

      GameLogic.new.space_combat!

      result = Result.find_by(round: @round, fleet: capital_fleet)
      result.update!(shield: 450, hull: 600, blasted: 0)

      GameLogic.new.finished!

      expect(capital_fleet.reload.shield).to eq(500)
      expect(capital_fleet.hull).to eq(600)

      @round.update!(combat_simulated: true)
      GameLogic.new.finished!

      expect(capital_fleet.reload.shield).to eq(500)
      expect(capital_fleet.hull).to eq(760)
    end

    it 'does not apply shield or hull damage to groupable units' do
      fighter_unit = create(:unit, type: 'Fighter', groupable: true, shield: 50, hull: 20)
      fighter_fleet = create(:fleet, unit: fighter_unit, squad: @squad_a, planet: planet, quantity: 10, shield: 50, hull: 20)

      GameLogic.new.space_combat!

      result = Result.find_by(round: @round, fleet: fighter_fleet)
      result.update!(shield: 10, hull: 5, blasted: 2)

      GameLogic.new.finished!

      expect(fighter_fleet.reload.quantity).to eq(8)
      expect(fighter_fleet.shield).to eq(50)
      expect(fighter_fleet.hull).to eq(20)
    end
  end
end