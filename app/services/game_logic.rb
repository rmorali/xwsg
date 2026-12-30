class GameLogic
  RECOVERY_RATE = 0.20
  MIN_HOME_WORLD_HOPS = 3 # ao menos 2 planetas entre home worlds
  MIN_OTHER_PLANET_HOPS = 2 # ao menos 1 planeta de distância (não adjacentes)
  MAX_ALLOCATION_ATTEMPTS = 50

  def initialize
    @squads = Squad.all
    @round = Round.current
    @setup = Setup.current
  end

  def new_game!
    @round = Round.reset!
    Planet.find_each { |p| p.update(credits: rand(20..100)) }
    Route.where(wormhole: true).destroy_all
    AssignObjectives.new.assign!

    squads = Squad.all.to_a
    distributed_by_squad = allocate_initial_planets(squads, @setup.initial_planets.to_i)
    excluded_planet_ids = distributed_by_squad.values.flatten.map(&:id).uniq

    SetWormhole.new.create!(excluded_planet_ids: excluded_planet_ids)

    squads.each do |squad|
      set_initial(squad)
      warp_fleets_for(squad, distributed_by_squad[squad.id] || [])
      AiFleet.new(squad).act!
    end
    group_all_planets!
  end

  def check_state!
    if @squads.all?(&:ready?) == true
      @round.next_phase!
      @squads.update_all(ready: nil)
      check_phase!
    end
  end

  def check_phase!
    strategy! if @round.strategy?
    space_combat! if @round.space_combat?
    finished! if @round.finished?
  end

  def strategy!; end

  def space_combat!
    UpdateFleet.new.move!
    group_all_planets!
    disembark_conflicted_planets!
    CreateResult.new.create!

    # Se nenhum planeta entrou em conflito após os saltos, pula o combate espacial
    # e encerra o turno automaticamente mantendo narrativas e demais rotinas de fim de turno
    if Result.where(round: @round).none?
      @round.next_phase!
      finished!
      return
    end

    # Gera automaticamente os BattleReports (estratégias por planeta) para os Squads controlados pela IA
    AiFleet.generate_combat_strategies!(@round)

    @round.update(combat_simulated: false)
    Squad.update_all(combat_ready: false)
    Squad.where(ai: true).find_each do |squad|
      squad.update(ready: true, combat_ready: true)
    end
  end

  def ground_combat!; end

  def finished!
    gemini = GeminiService.new(@round)

    # 1. Caso o combate ainda não tenha sido simulado pelo botão "Executar Combate", resolve agora
    unless @round.combat_simulated?
      begin
        gemini.resolve_combats!
      rescue StandardError => e
        Rails.logger.error("[GameLogic] Erro ao resolver combates via IA: #{e.message}")
      end
    end

    # 2. Gera a narrativa oficial em texto puro com base nos resultados já preenchidos
    begin
      gemini.generate_narrative!
    rescue StandardError => e
      Rails.logger.error("[GameLogic] Erro ao gerar narrativa via IA: #{e.message}")
    end

    # Captura IDs de frotas já bloqueadas do turno anterior para liberar após 1 rodada completa
    previously_blocked_ids = Fleet.where(blocked: true).pluck(:id)
    results = Result.where(round: @round).includes(:unit, :fleet).to_a

    # Processa carriers (carrier_id nil) antes das unidades embarcadas
    ordered_results = results.sort_by { |r| [r.carrier_id.present? ? 1 : 0, r.id] }

    # 3. Aplica baixas, fugas, capturas, danos de shield/hull e novos bloqueios deste turno
    captured_ids_this_turn = []
    blocked_ids_this_turn = []
    ordered_results.each do |result|
      applier = ApplyResult.new(result)
      applier.apply!
      captured_ids_this_turn.concat(applier.captured_fleet_ids)
      blocked_ids_this_turn.concat(applier.blocked_fleet_ids)
    end

    # 4. Libera bloqueios do turno anterior (expiram após 1 rodada completa, salvo se capturada ou bloqueada novamente neste turno)
    ids_to_unblock = previously_blocked_ids - (captured_ids_this_turn + blocked_ids_this_turn).uniq
    Fleet.where(id: ids_to_unblock).update_all(blocked: false) if ids_to_unblock.any?

    # 5. Recuperação gradual de até 20% por turno (apenas unidades não agrupáveis):
    #    recupera primeiro o shield até o máximo e, com o shield cheio, recupera até 20% do hull
    recover_fleets_integrity!

    # 6. Manutenção de frota (upkeep de 1% sobre unidades ativas após aplicação dos resultados, piso 0)
    Squad.find_each(&:apply_upkeep!)

    Squad.update_all(combat_ready: false)

    Squad.find_each do |squad|
      squad.credits += SetIncome.new(squad, Planet.first).total
      squad.save
    end

    UpdateFleet.new.build!
    Fleet.where('ready_in < ?', 0).update_all(ready_in: 0)
    group_all_planets!

    Squad.where(ai: true).find_each do |squad|
      AiFleet.new(squad).act!
    end

    Fleet.where('ready_in < ?', 0).update_all(ready_in: 0)
    group_all_planets!
  end

  def warp_fleets_for(squad, assigned_planets = nil)
    planets_quantity = @setup.initial_planets.to_i
    return if planets_quantity <= 0

    target_planets = assigned_planets.presence || Array.new(planets_quantity) { Planet.random || Planet.all.sample }.compact
    return if target_planets.empty?

    available = squad.credits.to_f / planets_quantity
    target_planets.each do |planet|
      for_facilities = available * 0.40
      for_capital_ships = available * 0.20
      for_fighters = available * 0.40

      # Facilities
      facility = Unit.allowed_for(squad.faction.name)
                     .where('type = ? AND credits <= ?', 'Facility', for_facilities)
                     .sample
      BuildFleet.new(1, facility, squad, planet).build! if facility

      # Capital Ships
      until for_capital_ships < 300
        capital_ship = Unit.allowed_for(squad.faction.name)
                           .where('type = ? AND credits <= ?', 'CapitalShip', for_capital_ships)
                           .sample
        break unless capital_ship

        BuildFleet.new(1, capital_ship, squad, planet).build!
        for_capital_ships -= capital_ship.credits
      end

      # Fighters
      fighter_budget = for_fighters / 2.0
      2.times do
        fighter = Unit.allowed_for(squad.faction.name)
                      .where('type = ? AND credits <= ?', 'Fighter', fighter_budget)
                      .sample
        next unless fighter && fighter.credits.to_i > 0

        BuildFleet.new((fighter_budget / fighter.credits).to_i, fighter, squad, planet).build!
      end

      GroupFleet.new(planet).group!
    end
  end

  def set_initial(squad)
    squad.update(credits: @setup.initial_credits)
  end

  private

  def allocate_initial_planets(squads, planets_per_squad)
    return {} if squads.empty? || planets_per_squad <= 0

    planets = Planet.all.to_a
    adjacency = build_planet_adjacency
    distance_cache = {}
    distances_for = lambda do |planet_id|
      distance_cache[planet_id] ||= bfs_distances(planet_id, adjacency)
    end

    MAX_ALLOCATION_ATTEMPTS.times do
      allocation = squads.each_with_object({}) { |squad, acc| acc[squad.id] = [] }
      home_world_ids = []
      used_planet_ids = []
      valid = true

      # 1. Home worlds com ao menos 2 planetas de distância entre si (>= 3 saltos)
      squads.shuffle.each do |squad|
        candidates = planets.select do |planet|
          next false if used_planet_ids.include?(planet.id)

          home_world_ids.all? do |hw_id|
            dist = distances_for.call(hw_id)[planet.id]
            dist.nil? || dist >= MIN_HOME_WORLD_HOPS
          end
        end

        if candidates.empty?
          valid = false
          break
        end

        chosen = candidates.sample
        allocation[squad.id] << chosen
        home_world_ids << chosen.id
        used_planet_ids << chosen.id
      end

      next unless valid

      # 2. Segundo e demais planetas com ao menos 1 planeta de distância (>= 2 saltos, não adjacentes)
      extra_slots = (planets_per_squad - 1)
      if extra_slots.positive?
        squad_turns = squads.flat_map { |squad| Array.new(extra_slots, squad) }.shuffle
        squad_turns.each do |squad|
          candidates = planets.select do |planet|
            next false if used_planet_ids.include?(planet.id)

            used_planet_ids.all? do |used_id|
              dist = distances_for.call(used_id)[planet.id]
              dist.nil? || dist >= MIN_OTHER_PLANET_HOPS
            end
          end

          if candidates.empty?
            valid = false
            break
          end

          chosen = candidates.sample
          allocation[squad.id] << chosen
          used_planet_ids << chosen.id
        end
      end

      return allocation if valid
    end

    raise StandardError, "Não foi possível alocar #{planets_per_squad} planeta(s) para #{squads.size} squads respeitando as distâncias mínimas."
  end

  def build_planet_adjacency
    adjacency = Hash.new { |hash, key| hash[key] = Set.new }
    Route.where(wormhole: [false, nil]).find_each do |route|
      a_id = route[:vector_a]
      b_id = route[:vector_b]
      next unless a_id && b_id

      adjacency[a_id].add(b_id)
      adjacency[b_id].add(a_id)
    end
    adjacency
  end

  def bfs_distances(origin_id, adjacency)
    distances = { origin_id => 0 }
    queue = [origin_id]

    until queue.empty?
      current = queue.shift
      current_distance = distances[current]

      adjacency[current].each do |neighbor_id|
        next if distances.key?(neighbor_id)

        distances[neighbor_id] = current_distance + 1
        queue << neighbor_id
      end
    end

    distances
  end

  def disembark_conflicted_planets!
    Planet.select(&:under_attack?).each do |planet|
      carrier_ids = planet.fleets.pluck(:id)
      embarked = Fleet.includes(:unit)
                      .where(planet_id: planet.id).where.not(carrier_id: nil)
                      .or(Fleet.includes(:unit).where(carrier_id: carrier_ids))

      to_disembark_ids = embarked.reject { |f| keep_embarked_in_conflict?(f) }.map(&:id)
      next if to_disembark_ids.empty?

      Fleet.where(id: to_disembark_ids).update_all(planet_id: planet.id, carrier_id: nil)
      GroupFleet.new(planet).group!
    end
  end

  def keep_embarked_in_conflict?(fleet)
    return true if fleet.in_production?

    unit = fleet.unit
    return false unless unit
    return false if unit.type == 'Warrior'

    unit.terrain.to_s.casecmp('ground').zero? || CombatEngine::GROUND_TYPES.include?(unit.type)
  end

  def group_all_planets!
    Planet.find_each do |planet|
      GroupFleet.new(planet).group!
    end
  end

  def recover_fleets_integrity!
    Fleet.includes(:unit).find_each do |fleet|
      unit = fleet.unit
      next unless unit && !unit.groupable?
      next if fleet.in_production?

      max_shield = unit.shield.to_i
      max_hull   = unit.hull.to_i
      cur_shield = fleet.shield.nil? ? max_shield : fleet.shield.to_i
      cur_hull   = fleet.hull.nil? ? max_hull : fleet.hull.to_i

      new_shield = cur_shield
      new_hull   = cur_hull

      if max_shield > 0 && cur_shield < max_shield
        shield_recovery = [(max_shield * RECOVERY_RATE).ceil, 1].max
        new_shield = [cur_shield + shield_recovery, max_shield].min
      elsif max_hull > 0 && cur_hull < max_hull
        hull_recovery = [(max_hull * RECOVERY_RATE).ceil, 1].max
        new_hull = [cur_hull + hull_recovery, max_hull].min
      end

      if new_shield != cur_shield || new_hull != cur_hull
        fleet.update_columns(shield: new_shield, hull: new_hull)
      end
    end
  end
end