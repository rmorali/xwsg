require 'rails_helper'

RSpec.describe AiFleet, type: :service do
  let(:faction)  { create(:faction) }
  let(:planet_a) { create(:planet, credits: 100) }
  let(:planet_b) { create(:planet, credits: 100) }
  let(:planet_c) { create(:planet, credits: 500) }

  before do
    @round = create(:round)
    allow(@round).to receive(:number).and_return(2)
    allow(Round).to receive(:current).and_return(@round)

    @setup = create(:setup, initial_credits: 4000)
    allow(Setup).to receive(:current).and_return(@setup)

    create(:route, vector_a: planet_a, vector_b: planet_b)
    create(:route, vector_a: planet_a, vector_b: planet_c)

    @ai_squad    = create(:squad, faction: faction, ai: true, ai_level: 4, credits: 5000)
    @enemy_squad = create(:squad, faction: create(:faction, name: 'Rebel'), ai: false)

    @fighter     = create(:unit, type: 'Fighter', hyperdrive: 1, free_jump: true, credits: 100, weight: 2, laser_attack: 20, shield: 50, hull: 50, armable: true)
    @interceptor = create(:unit, type: 'Interceptor', hyperdrive: 1, free_jump: true, credits: 130, weight: 2, laser_attack: 30, shield: 40, hull: 40)
    @bomber      = create(:unit, type: 'Bomber', hyperdrive: 1, free_jump: true, credits: 150, weight: 3, ordnance_attack: 40, shield: 60, hull: 60, armable: true)
    @tie_no_hd   = create(:unit, type: 'Fighter', hyperdrive: 0, free_jump: false, credits: 60, weight: 2, laser_attack: 15, shield: 0, hull: 40)
    @capital     = create(:unit, type: 'CapitalShip', hyperdrive: 1, free_jump: true, credits: 600, capacity: 12, weight: 20, laser_attack: 80, shield: 500, hull: 500)
    @transport   = create(:unit, type: 'LightTransport', hyperdrive: 1, free_jump: true, credits: 300, capacity: 8, weight: 5, armable: true)
    @infantry    = create(:unit, type: 'Infantry', terrain: 'Ground', hyperdrive: 0, credits: 20, weight: 1, carriable: true)
    @warrior     = create(:unit, type: 'Warrior', terrain: 'Ground', hyperdrive: 1, free_jump: true, credits: 250, weight: 1, groupable: false, carriable: true)
    @facility    = create(:unit, type: 'Facility', credits: 1200)
    @armament_cm = create(:unit, name: 'CM+Chf', type: 'Armament', credits: 50)
    @armament_pt = create(:unit, name: 'PT+Chf', type: 'Armament', credits: 60)

    [
      @fighter, @interceptor, @bomber, @tie_no_hd, @capital,
      @transport, @infantry, @warrior, @facility, @armament_cm, @armament_pt
    ].each do |u|
      u.update!(factions: [faction.name])
    end
  end

  describe '.generate_combat_strategies!' do
    let!(:ai_fleet)    { create(:fleet, squad: @ai_squad, planet: planet_a, unit: @capital, quantity: 1, round: @round) }
    let!(:enemy_fleet) { create(:fleet, squad: @enemy_squad, planet: planet_a, unit: @facility, quantity: 1, round: @round) }
    let!(:ai_result)   { create(:result, round: @round, squad: @ai_squad, planet: planet_a, fleet: ai_fleet, unit: @capital, quantity: 1) }
    let!(:en_result)   { create(:result, round: @round, squad: @enemy_squad, planet: planet_a, fleet: enemy_fleet, unit: @facility, quantity: 1) }

    it 'does not create BattleReport for Easy AI (level 1)' do
      @ai_squad.update!(ai_level: 1)

      expect { AiFleet.generate_combat_strategies!(@round) }
        .not_to change(BattleReport, :count)
    end

    it 'creates tactical capture/siege and shield-retreat strategy for Medium AI (level 2)' do
      @ai_squad.update!(ai_level: 2)

      AiFleet.generate_combat_strategies!(@round)
      report = BattleReport.find_by(round: @round, squad: @ai_squad, planet: planet_a)

      expect(report).to be_present
      expect(report.content).to include('Manter cerco e bloquear a Facility inimiga')
      expect(report.content).to include('fuga tática caso percam 100% do shield')
    end

    it 'creates total annihilation strategy for Hard (level 3) and Insane (level 4) AI' do
      @ai_squad.update!(ai_level: 4)

      AiFleet.generate_combat_strategies!(@round)
      report = BattleReport.find_by(round: @round, squad: @ai_squad, planet: planet_a)

      expect(report).to be_present
      expect(report.content).to include('Combate total até a aniquilação completa')
      expect(report.content).to include('Aproveitar superioridade tática')
    end
  end

  describe 'Produção Proporcional, Warriors e Expansão (Facilities)' do
    it 'recruta Warrior faltante e produz mix de unidades em Facility pronta' do
      @ai_squad.update!(credits: 2500)
      create(:fleet, squad: @ai_squad, planet: planet_a, unit: @facility, quantity: 1, ready_in: 0, round: @round)

      AiFleet.new(@ai_squad).act!

      produced = Fleet.joins(:unit).where(squad: @ai_squad, planet: planet_a).where.not(units: { type: 'Facility' })
      expect(produced.joins(:unit).where(units: { type: 'Warrior' }).count).to eq(1)
      expect(produced.joins(:unit).where(units: { type: 'Fighter' }).sum(:quantity)).to be >= 2
      expect(produced.sum(:quantity)).to be >= 4
    end

    it 'não recruta Warrior duplicado se já estiver vivo no esquadrão' do
      @ai_squad.update!(credits: 2500)
      create(:fleet, squad: @ai_squad, planet: planet_a, unit: @facility, quantity: 1, ready_in: 0, round: @round)
      create(:fleet, squad: @ai_squad, planet: planet_b, unit: @warrior, quantity: 1, ready_in: 0, round: @round)

      AiFleet.new(@ai_squad).act!

      warriors = Fleet.joins(:unit).where(squad: @ai_squad, units: { type: 'Warrior' })
      expect(warriors.count).to eq(1)
    end

    it 'constrói no máximo 1 Facility por planeta quando há saldo excedente e guarnição' do
      @ai_squad.update!(credits: 4500)
      create(:fleet, squad: @ai_squad, planet: planet_a, unit: @fighter, quantity: 3, ready_in: 0, round: @round)
      create(:fleet, squad: @ai_squad, planet: planet_c, unit: @fighter, quantity: 2, ready_in: 0, round: @round)

      AiFleet.new(@ai_squad).act!

      facilities = Fleet.joins(:unit).where(squad: @ai_squad, units: { type: 'Facility' })
      expect(facilities.count).to eq(1)
      expect(facilities.first.planet).to eq(planet_c)
    end

    it 'nunca constrói segunda Facility em planeta que já possui uma' do
      @ai_squad.update!(credits: 6000)
      create(:fleet, squad: @ai_squad, planet: planet_a, unit: @facility, quantity: 1, ready_in: 0, round: @round)
      create(:fleet, squad: @ai_squad, planet: planet_b, unit: @facility, quantity: 1, ready_in: 2, round: @round)
      create(:fleet, squad: @ai_squad, planet: planet_c, unit: @facility, quantity: 1, ready_in: 0, round: @round)

      expect { AiFleet.new(@ai_squad).act! }
        .not_to change { Fleet.joins(:unit).where(squad: @ai_squad, units: { type: 'Facility' }).count }
    end
  end

  describe 'Equipamento de Armamentos (Seletivo e PT/PT+Chf obrigatório para Bombers e LightTransports)' do
    it 'equipa Bombers e LightTransports exclusivamente com PT+Chf e Fighters com CM+Chf' do
      @ai_squad.update!(ai_level: 4, credits: 1000)
      allow_any_instance_of(AiFleet).to receive(:rand).and_return(1)

      bomber_fleet    = create(:fleet, squad: @ai_squad, planet: planet_a, unit: @bomber, quantity: 2, ready_in: 0, round: @round)
      transport_fleet = create(:fleet, squad: @ai_squad, planet: planet_a, unit: @transport, quantity: 1, ready_in: 0, round: @round)
      fighter_fleet   = create(:fleet, squad: @ai_squad, planet: planet_a, unit: @fighter, quantity: 2, ready_in: 0, round: @round)

      AiFleet.new(@ai_squad).act!

      expect(bomber_fleet.reload.armament).to eq(@armament_pt)
      expect(transport_fleet.reload.armament).to eq(@armament_pt)
      expect(fighter_fleet.reload.armament).to eq(@armament_cm)
    end

    it 'nunca equipa Bomber ou LightTransport com CM se houver apenas CM acessível' do
      @ai_squad.update!(ai_level: 4, credits: 55) # Paga CM (50), mas não PT (60)
      allow_any_instance_of(AiFleet).to receive(:rand).and_return(1)

      bomber_fleet    = create(:fleet, squad: @ai_squad, planet: planet_a, unit: @bomber, quantity: 2, ready_in: 0, round: @round)
      transport_fleet = create(:fleet, squad: @ai_squad, planet: planet_a, unit: @transport, quantity: 1, ready_in: 0, round: @round)

      AiFleet.new(@ai_squad).act!

      expect(bomber_fleet.reload.armament).to be_nil
      expect(transport_fleet.reload.armament).to be_nil
    end

    it 'não arma as naves quando a rolagem excede a probabilidade da IA' do
      @ai_squad.update!(ai_level: 4, credits: 1000)
      allow_any_instance_of(AiFleet).to receive(:rand).and_return(90)

      bomber_fleet = create(:fleet, squad: @ai_squad, planet: planet_a, unit: @bomber, quantity: 2, ready_in: 0, round: @round)

      AiFleet.new(@ai_squad).act!

      expect(bomber_fleet.reload.armament).to be_nil
    end
  end

  describe 'Guarnição Obrigatória (Facilities prontas, em construção e CapitalShips)' do
    before do
      @ai_squad.update!(ai_level: 4, credits: 0)
      allow_any_instance_of(AiFleet).to receive(:rand).and_return(1)
    end

    it 'nunca deixa uma Facility em construção (ready_in > 0) desguarnecida' do
      create(:fleet, squad: @ai_squad, planet: planet_a, unit: @facility, quantity: 1, ready_in: 2, round: @round)
      only_escort = create(:fleet, squad: @ai_squad, planet: planet_a, unit: @interceptor, quantity: 2, ready_in: 0, round: @round)

      AiFleet.new(@ai_squad).act!

      expect(only_escort.reload.destination).to be_nil
    end

    it 'nunca deixa uma Facility pronta totalmente desguarnecida' do
      create(:fleet, squad: @ai_squad, planet: planet_a, unit: @facility, quantity: 1, ready_in: 0, round: @round)
      only_escort = create(:fleet, squad: @ai_squad, planet: planet_a, unit: @interceptor, quantity: 1, ready_in: 0, round: @round)

      AiFleet.new(@ai_squad).act!

      expect(only_escort.reload.destination).to be_nil
    end

    it 'mantém até 10 tropas terrestres na superfície de planeta com Facility e embarca o excedente' do
      create(:fleet, squad: @ai_squad, planet: planet_a, unit: @facility, quantity: 1, ready_in: 0, round: @round)
      create(:fleet, squad: @ai_squad, planet: planet_a, unit: @interceptor, quantity: 2, ready_in: 0, round: @round)
      transport = create(:fleet, squad: @ai_squad, planet: planet_a, unit: @transport, quantity: 1, ready_in: 0, round: @round)
      troops    = create(:fleet, squad: @ai_squad, planet: planet_a, unit: @infantry, quantity: 14, ready_in: 0, round: @round)

      AiFleet.new(@ai_squad).act!

      surface_troops = Fleet.where(squad: @ai_squad, planet: planet_a, unit: @infantry, carrier_id: nil).sum(:quantity)
      embarked_troops = Fleet.where(squad: @ai_squad, planet: planet_a, unit: @infantry, carrier: transport).sum(:quantity)

      expect(surface_troops).to eq(10)
      expect(embarked_troops).to eq(4)
    end
  end

  describe 'Logística de Embarque e Movimentação Tática' do
    before do
      @ai_squad.update!(ai_level: 3, credits: 0)
      allow_any_instance_of(AiFleet).to receive(:rand).and_return(1)
    end

    it 'embarca Fighters em LightTransport e despacha a Task Force' do
      transport = create(:fleet, squad: @ai_squad, planet: planet_a, unit: @transport, quantity: 1, ready_in: 0, round: @round)
      create(:fleet, squad: @ai_squad, planet: planet_a, unit: @fighter, quantity: 3, ready_in: 0, round: @round)

      AiFleet.new(@ai_squad).act!

      expect(Fleet.where(carrier: transport).sum(:quantity)).to eq(3)
      expect(transport.reload.destination).not_to be_nil
    end

    it 'move CapitalShip quando possui Fighters de escolta' do
      capital = create(:fleet, squad: @ai_squad, planet: planet_a, unit: @capital, quantity: 1, ready_in: 0, round: @round)
      create(:fleet, squad: @ai_squad, planet: planet_a, unit: @fighter, quantity: 4, ready_in: 0, round: @round)

      AiFleet.new(@ai_squad).act!

      expect(capital.reload.destination).not_to be_nil
    end
  end

  describe 'Inteligência de Vizinhos (Nível 4 - Insane)' do
    before do
      @ai_squad.update!(ai_level: 4, credits: 0)
      allow_any_instance_of(AiFleet).to receive(:rand).and_return(1)
    end

    it 'evita ataque suicida contra planeta vizinho com força inimiga muito superior' do
      create(:fleet, squad: @enemy_squad, planet: planet_b, unit: @capital, quantity: 4, ready_in: 0, round: @round)
      small_patrol = create(:fleet, squad: @ai_squad, planet: planet_a, unit: @interceptor, quantity: 2, ready_in: 0, round: @round)

      AiFleet.new(@ai_squad).act!

      expect(small_patrol.reload.destination).not_to eq(planet_b)
    end

    it 'ataca o planeta inimigo mais fraco quando possui superioridade de combate' do
      create(:fleet, squad: @enemy_squad, planet: planet_b, unit: @fighter, quantity: 2, ready_in: 0, round: @round)
      create(:fleet, squad: @enemy_squad, planet: planet_c, unit: @capital, quantity: 5, ready_in: 0, round: @round)

      create(:fleet, squad: @ai_squad, planet: planet_a, unit: @interceptor, quantity: 1, ready_in: 0, round: @round)
      strike_cap = create(:fleet, squad: @ai_squad, planet: planet_a, unit: @capital, quantity: 1, ready_in: 0, round: @round)
      create(:fleet, squad: @ai_squad, planet: planet_a, unit: @fighter, quantity: 5, ready_in: 0, round: @round)

      AiFleet.new(@ai_squad).act!

      expect(strike_cap.reload.destination).to eq(planet_b)
    end
  end

  describe 'Produção Terrestre (Infantry, Artillery, Outpost) e IA Easy competitiva' do
    let!(:artillery) do
      u = create(:unit, type: 'Artillery', terrain: 'Ground', hyperdrive: 0, credits: 100, weight: 2, carriable: true, siege_power: 20)
      u.update!(factions: [faction.name])
      u
    end

    let!(:outpost) do
      u = create(:unit, type: 'Outpost', terrain: 'Ground', hyperdrive: 0, credits: 400, weight: 10, hull: 400, shield: 200)
      u.update!(factions: [faction.name])
      u
    end

    it 'constrói Outpost no nível Easy antes de ocupar a Facility com produção espacial' do
      @ai_squad.update!(ai_level: 1, credits: 2500)
      create(:fleet, squad: @ai_squad, planet: planet_a, unit: @facility, quantity: 1, ready_in: 0, round: @round)

      AiFleet.new(@ai_squad).act!

      outposts = Fleet.joins(:unit).where(squad: @ai_squad, planet: planet_a, units: { type: 'Outpost' })
      expect(outposts.count).to eq(1)
    end

    it 'garante pacote terrestre mínimo de Infantry e Artillery no estaleiro' do
      @ai_squad.update!(ai_level: 2, credits: 3000)
      create(:fleet, squad: @ai_squad, planet: planet_a, unit: @facility, quantity: 1, ready_in: 0, round: @round)
      create(:fleet, squad: @ai_squad, planet: planet_a, unit: outpost, quantity: 1, ready_in: 0, round: @round)

      AiFleet.new(@ai_squad).act!

      inf_qty = Fleet.joins(:unit).where(squad: @ai_squad, planet: planet_a, units: { type: 'Infantry' }).sum(:quantity)
      art_qty = Fleet.joins(:unit).where(squad: @ai_squad, planet: planet_a, units: { type: 'Artillery' }).sum(:quantity)
      expect(inf_qty).to be >= 10
      expect(art_qty).to be >= 2
    end

    it 'mantém ao menos 1 escolta na Facility durante movimentação do nível Easy' do
      @ai_squad.update!(ai_level: 1, credits: 0)
      allow_any_instance_of(AiFleet).to receive(:rand).and_return(1)

      create(:fleet, squad: @ai_squad, planet: planet_a, unit: @facility, quantity: 1, ready_in: 0, round: @round)
      only_escort = create(:fleet, squad: @ai_squad, planet: planet_a, unit: @fighter, quantity: 1, ready_in: 0, round: @round)

      AiFleet.new(@ai_squad).act!

      expect(only_escort.reload.destination).to be_nil
    end
  end
end