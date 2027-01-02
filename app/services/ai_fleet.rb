# frozen_string_literal: true

class AiFleet
  FIGHTER_TYPES   = %w[Fighter Interceptor Bomber].freeze
  TRANSPORT_TYPES = %w[LightTransport HeavyTransport].freeze
  GROUND_TYPES    = %w[Infantry Artillery Warrior Outpost].freeze
  TROOP_TYPES     = %w[Infantry Artillery].freeze
  CRITICAL_ASSETS = %w[Facility CapitalShip Outpost].freeze
  STATIC_ASSETS   = %w[Facility Outpost].freeze
  PT_ARMED_TYPES  = %w[Bomber LightTransport].freeze

  # Proporção alvo da frota espacial (níveis Medium / Hard / Insane)
  BASE_SPACE_RATIOS = {
    'Fighter'        => 0.40,
    'Interceptor'    => 0.22,
    'Bomber'         => 0.17,
    'LightTransport' => 0.06,
    'CapitalShip'    => 0.15
  }.freeze

  def initialize(squad = nil)
    @squad = squad
    @setup = Setup.current
    @round = Round.current
    @level = (@squad&.ai_level || 1).clamp(1, 4)
    @targeted_planets = []
  end

  # Gera as estratégias (BattleReport por planeta) para todos os esquadrões IA em conflito no turno
  def self.generate_combat_strategies!(round = Round.current)
    return unless round

    ai_squads = Squad.where(ai: true).to_a
    return if ai_squads.empty?

    results_by_planet = Result.where(round: round).includes(:unit, :squad, :planet, :armament).group_by(&:planet)

    results_by_planet.each do |planet, planet_results|
      next unless planet

      ai_squads.each do |squad|
        my_results = planet_results.select { |r| r.squad_id == squad.id }
        next if my_results.empty?

        enemy_results = planet_results.reject { |r| r.squad_id == squad.id }
        strategy_text = new(squad).compose_battle_strategy(planet, my_results, enemy_results)
        next if strategy_text.blank?

        report = BattleReport.find_or_initialize_by(
          round_id: round.id,
          squad_id: squad.id,
          planet_id: planet.id
        )
        report.content = strategy_text
        report.save!
      rescue ActiveRecord::RecordNotUnique
        report = BattleReport.find_by!(round_id: round.id, squad_id: squad.id, planet_id: planet.id)
        report.update!(content: strategy_text)
      end
    end
  end

  def act!
    return unless @squad&.ai == true

    organize_planets!

    # 1. EXPANSÃO ECONÔMICA E DEFENSIVA (FACILITY & OUTPOST)
    # Executa antes de produce_at! para ter orçamento real e Facilities ainda livres (builder? == true)
    unless easy?
      expansion_ratio = medium? ? 0.35 : 0.45
      expansion_threshold = [(@setup&.initial_credits.to_i * expansion_ratio), 1500].max
      build_facility! if @squad.credits >= expansion_threshold
    end
    build_outpost!
    organize_planets!

    # 2. PRODUÇÃO NOS ESTALEIROS (FACILITIES PRONTAS E NÃO BLOQUEADAS)
    ready_facilities = squad_fleets.select { |f| f.type == 'Facility' && !f.in_production? && !f.blocked? }

    if ready_facilities.any?
      ordered_facilities = if insane?
                             ready_facilities.sort_by do |fac|
                               intel = neighbor_intel(fac.planet)
                               -(intel[:enemy_power] + intel[:neutral_credits])
                             end
                           else
                             ready_facilities
                           end

      arm_reserve_ratio = easy? ? 0.05 : 0.12
      arm_reserve = (@squad.credits * arm_reserve_ratio).floor
      usable_credits = [@squad.credits - arm_reserve, 0].max
      budget_per_facility = usable_credits / ordered_facilities.count

      ordered_facilities.each do |facility|
        produce_at!(facility, budget_per_facility)
      end
    end

    organize_planets!

    # 3. GUARNIÇÃO TERRESTRE E EMBARQUE LOGÍSTICO (todos os níveis)
    allied_planets.each do |planet|
      deploy_planet_ground_garrison!(planet)
      embark_planet_forces!(planet)
    end

    organize_planets!

    # 4. EQUIPAR OGIVAS / ARMAMENTOS (todos os níveis, com chance crescente)
    squad_fleets.each { |fleet| arm!(fleet) }

    # 5. FORMAÇÃO DE TASK FORCES E MOVIMENTAÇÃO TÁTICA
    allied_planets.each do |planet|
      dispatch_task_forces!(planet)
    end
  ensure
    mark_squad_ready!
  end

  # Prompts básicos simplificados e objetivos por nível de IA (1..4)
  def compose_battle_strategy(_planet, my_results, enemy_results)
    # Nível 1 (Easy): sem estratégia tática
    return nil if easy?

    has_ground    = my_results.any? { |r| %w[Infantry Artillery Warrior].include?(r.unit&.type) }
    has_warriors  = my_results.any? { |r| r.unit&.type == 'Warrior' }
    has_artillery = my_results.any? { |r| r.unit&.type == 'Artillery' }
    has_capitals  = my_results.any? { |r| r.unit&.type == 'CapitalShip' }
    has_fragile   = my_results.any? { |r| r.unit && !r.unit.groupable? && !STATIC_ASSETS.include?(r.unit.type) }

    enemy_facility = enemy_results.any? { |r| r.unit&.type == 'Facility' }
    enemy_capital  = enemy_results.any? { |r| r.unit&.type == 'CapitalShip' }
    enemy_outpost  = enemy_results.any? { |r| r.unit&.type == 'Outpost' }
    can_capture    = (has_ground || has_warriors) && (enemy_facility || enemy_capital || enemy_outpost)

    if medium?
      parts = []
      if can_capture
        parts << 'Capture ou bloqueie estruturas inimigas (CapitalShip, Facility ou Outpost).'
      elsif has_capitals && enemy_facility
        parts << 'Bloqueie a Facility inimiga após eliminar a escolta.'
      end
      parts << 'Use Artillery para destruir o Outpost inimigo.' if has_artillery && enemy_outpost
      parts << 'Engaje normalmente os demais alvos.'
      parts << 'Recue unidades não agrupáveis se sofrerem perdas graves.' if has_fragile
      parts.join(' ')
    elsif hard?
      parts = if can_capture
                ['Lute até o fim e tente capturar estruturas inimigas com suas tropas de abordagem.']
              else
                ['Lute até o fim para destruir tudo. Não capture.']
              end
      parts << 'Foque em demolir ou capturar a Facility inimiga.' if enemy_facility
      parts << 'Foque nas CapitalShips inimigas.' if !enemy_facility && enemy_capital
      parts << 'Use Artillery para destruir o Outpost inimigo.' if enemy_outpost
      parts.join(' ')
    else
      # Nível 4 (Insane)
      parts = if can_capture
                ['Lute até o fim com fogo focado (focus) e capture estruturas inimigas quando houver tropas de abordagem disponíveis.']
              else
                ['Lute até o fim com fogo focado (focus). Não capture.']
              end
      if enemy_facility
        parts << 'Elimine a escolta e neutralize a Facility.'
      elsif enemy_capital
        parts << 'Concentre fogo nas CapitalShips mais fortes primeiro.'
      end
      parts << 'Use Artillery contra o Outpost inimigo.' if enemy_outpost
      parts.join(' ')
    end
  end

  private

  def mark_squad_ready!
    return unless @squad&.ai == true

    @squad.update_columns(ready: true) unless @squad.reload.ready?
  end

  def easy?   = @level == 1
  def medium? = @level == 2
  def hard?   = @level == 3
  def insane? = @level == 4

  def squad_fleets
    Fleet.includes(:unit, :planet, :destination, :carrier).where(squad: @squad).to_a
  end

  def allied_planets
    Planet.joins(:fleets).where(fleets: { squad: @squad }).distinct.to_a
  end

  def organize_planets!
    allied_planets.each do |planet|
      GroupFleet.new(planet).group!
    end
  end

  def unit_cost_for(unit, qty = 1)
    @squad.respond_to?(:effective_unit_cost) ? @squad.effective_unit_cost(unit, qty) : (unit.credits.to_i * qty)
  end

  # ==========================================================================
  # 1. PRODUÇÃO PROPORCIONAL NOS ESTALEIROS (FACILITIES)
  # ==========================================================================
  def produce_at!(facility, available_budget)
    planet = facility.planet
    budget = available_budget.to_i
    return if budget <= 0

    local_fleets     = Fleet.includes(:unit).where(squad: @squad, planet: planet).to_a
    local_capitals   = local_fleets.select { |f| f.type == 'CapitalShip' }.sum(&:quantity)
    local_fighters   = local_fleets.select { |f| FIGHTER_TYPES.include?(f.type) }.sum(&:quantity)
    local_transports = local_fleets.select { |f| TRANSPORT_TYPES.include?(f.type) }.sum(&:quantity)
    local_infantry   = local_fleets.select { |f| f.type == 'Infantry' }.sum(&:quantity)
    local_artillery  = local_fleets.select { |f| f.type == 'Artillery' }.sum(&:quantity)
    has_cap_building = local_fleets.any? { |f| f.type == 'CapitalShip' && f.in_production? }

    intel = insane? ? neighbor_intel(planet) : {}

    # Passo A: Escolta mínima de 2 Fighters
    if local_fighters < 2
      budget = buy_unit_type(budget, planet, facility, 'Fighter', max_qty: 2 - local_fighters, intel: intel)
    end

    # Passo B: Transporte leve e pacote terrestre mínimo (Infantry + Artillery)
    if local_transports.zero? && budget >= 200
      new_budget = buy_unit_type(budget, planet, facility, 'LightTransport', max_qty: 1, intel: intel)
      if new_budget < budget
        budget = new_budget
        local_transports += 1
      end
    end

    min_infantry  = easy? ? 10 : (medium? ? 12 : 15)
    min_artillery = easy? ? 2 : (medium? ? 3 : 4)

    if local_infantry < min_infantry && budget >= 50
      budget = buy_unit_type(budget, planet, facility, 'Infantry', max_qty: min_infantry - local_infantry, intel: intel)
    end

    if local_artillery < min_artillery && budget >= 100
      budget = buy_unit_type(budget, planet, facility, 'Artillery', max_qty: min_artillery - local_artillery, intel: intel)
    end

    # Passo C (Todos os níveis): Recrutar os 2 Warriors da facção se ausentes (após escolta e guarnição básica)
    budget = recruit_missing_warriors(budget, planet, facility)
    return if budget <= 0

    # Passo D: Produção balanceada por déficit (respeitando producing_time de CapitalShip)
    4.times do
      break if budget <= 0

      ranked_types = ranked_unit_types_by_deficit(local_capitals, local_transports, has_cap_building, intel)
      purchased_in_cycle = false

      ranked_types.each do |unit_type|
        next if unit_type == 'CapitalShip' && (local_capitals >= 1 || has_cap_building)
        next if unit_type == 'LightTransport' && local_transports >= 3

        max_batch = case unit_type
                    when 'CapitalShip', 'LightTransport' then 1
                    when 'Infantry'                      then 10
                    when 'Artillery'                     then 4
                    else easy? ? 2 : 3
                    end

        new_budget = buy_unit_type(budget, planet, facility, unit_type, max_qty: max_batch, intel: intel)

        if new_budget < budget
          budget = new_budget
          if unit_type == 'CapitalShip'
            local_capitals += 1
            has_cap_building = true
          end
          local_transports += 1 if unit_type == 'LightTransport'
          purchased_in_cycle = true
          break
        end
      end

      break unless purchased_in_cycle
    end
  end

  def recruit_missing_warriors(budget, planet, facility)
    faction_warriors = Unit.allowed_for(@squad.faction.name).where(type: 'Warrior').to_a
    return budget if faction_warriors.empty?

    alive_warrior_unit_ids = Fleet.joins(:unit)
                                  .where(squad: @squad, units: { type: 'Warrior' })
                                  .where('fleets.quantity > 0')
                                  .pluck(:unit_id)

    faction_warriors.each do |warrior_unit|
      next if alive_warrior_unit_ids.include?(warrior_unit.id)

      cost = unit_cost_for(warrior_unit, 1)
      next if cost <= 0 || budget < cost

      if BuildFleet.new(1, warrior_unit, @squad, planet, facility).build!
        budget -= cost
      end
    end

    budget
  end

  def ranked_unit_types_by_deficit(local_capitals, local_transports, has_cap_building, intel)
    all_units = squad_fleets.reject { |f| %w[Facility Warrior Outpost].include?(f.type) }
    total_qty = all_units.sum(&:quantity).to_f

    ratios = BASE_SPACE_RATIOS.dup
    ratios['Infantry']  = 0.22
    ratios['Artillery'] = 0.12

    if medium?
      ratios['CapitalShip'] += 0.08
      ratios['Fighter']     -= 0.08
    elsif hard? || insane?
      ratios['Bomber']         += 0.06
      ratios['Fighter']        += 0.04
      ratios['LightTransport'] -= 0.02
    end

    if insane? && intel.present?
      if intel[:enemy_capitals].to_i > 0
        ratios['Bomber']  += 0.12
        ratios['Fighter'] -= 0.07
      end
      if intel[:enemy_fighters].to_i > 3
        ratios['Interceptor'] += 0.10
        ratios['CapitalShip'] -= 0.05
      end
    end

    sum_weights = ratios.values.sum.to_f
    ratios.transform_values! { |v| [v, 0.02].max / sum_weights }

    if total_qty < 5
      return %w[Fighter LightTransport Infantry Artillery Interceptor Bomber CapitalShip]
    end

    ratios.keys.sort_by do |type|
      next 999 if type == 'CapitalShip' && (local_capitals >= 1 || has_cap_building)
      next 999 if type == 'LightTransport' && local_transports >= 3

      current_qty   = all_units.select { |f| f.type == type }.sum(&:quantity)
      current_ratio = current_qty / total_qty
      -(ratios[type] - current_ratio)
    end
  end

  # Compra mantendo o mesmo modelo (unit_id) dentro do mesmo type e respeitando desconto dinâmico
  def buy_unit_type(budget, planet, facility, unit_type, max_qty: 3, intel: {})
    existing_unit_id = Fleet.joins(:unit)
                            .where(squad: @squad, units: { type: unit_type })
                            .where('fleets.quantity > 0')
                            .pick(:unit_id)

    scope = Unit.allowed_for(@squad.faction.name).where(type: unit_type)
    scope = scope.where(id: existing_unit_id) if existing_unit_id.present?

    affordable_units = scope.to_a.select { |u| unit_cost_for(u, 1) > 0 && unit_cost_for(u, 1) <= budget }
    return budget if affordable_units.empty?

    chosen = select_best_unit(affordable_units, intel)
    unit_cost = unit_cost_for(chosen, 1)
    return budget if chosen.nil? || unit_cost <= 0

    affordable_qty = (budget / unit_cost).to_i
    qty = [affordable_qty, max_qty].min
    return budget if qty <= 0

    if BuildFleet.new(qty, chosen, @squad, planet, facility).build!
      budget - (qty * unit_cost)
    else
      budget
    end
  end

  def select_best_unit(units, intel)
    return units.sample if easy?
    return units.min_by { |u| unit_cost_for(u, 1) } if medium? && units.first&.type == 'Infantry'

    if insane? && intel.present?
      return units.max_by do |u|
        score = unit_cost_for(u, 1).to_f
        score += u.ordnance_attack.to_i * 12 if intel[:enemy_capitals].to_i > 0
        score += u.laser_attack.to_i * 10    if intel[:enemy_fighters].to_i > 0
        score += u.siege_power.to_i * 10
        score += u.capacity.to_i * 5
        score += u.hyperdrive.to_i * 35
        score
      end
    end

    units.max_by { |u| unit_cost_for(u, 1) }
  end

  # ==========================================================================
  # 2. EXPANSÃO ECONÔMICA E DEFENSIVA (FACILITY & OUTPOST)
  # ==========================================================================
  def build_facility!
    max_budget = @squad.credits * 0.75
    available_facilities = Unit.allowed_for(@squad.faction.name)
                               .where(type: 'Facility')
                               .to_a
                               .select { |u| unit_cost_for(u, 1) > 0 && unit_cost_for(u, 1) <= max_budget }
    return if available_facilities.empty?

    facility_unit = available_facilities.max_by { |u| unit_cost_for(u, 1) }
    planet = best_planet_for_facility
    return if facility_unit.nil? || planet.nil?

    BuildFleet.new(1, facility_unit, @squad, planet).build!
    GroupFleet.new(planet).group!
  end

  def build_outpost!
    # Não acumula muitos Outposts simultâneos em produção
    building_outposts = Fleet.joins(:unit)
                             .where(squad: @squad, units: { type: 'Outpost' })
                             .where('ready_in > 0')
                             .count
    max_concurrent = if insane?
                       3
                     elsif hard?
                       2
                     else
                       1
                     end
    return if building_outposts >= max_concurrent

    # No nível Easy, constrói no máximo 1 Outpost defensivo no total
    if easy?
      total_outposts = Fleet.joins(:unit).where(squad: @squad, units: { type: 'Outpost' }).count
      return if total_outposts >= 1
    end

    budget_ratio = easy? ? 0.25 : (medium? ? 0.35 : 0.45)
    max_budget = @squad.credits * budget_ratio
    available_outposts = Unit.allowed_for(@squad.faction.name)
                             .where(type: 'Outpost')
                             .to_a
                             .select { |u| unit_cost_for(u, 1) > 0 && unit_cost_for(u, 1) <= max_budget }
    return if available_outposts.empty?

    outpost_unit = insane? ? available_outposts.max_by { |u| u.hull.to_i + u.shield.to_i } : available_outposts.min_by { |u| unit_cost_for(u, 1) }
    planet = best_planet_for_outpost
    return if outpost_unit.nil? || planet.nil?

    # Igual à construção de Facility: usa a unidade construtora (builder?) posicionada no planeta
    BuildFleet.new(1, outpost_unit, @squad, planet).build!
    GroupFleet.new(planet).group!
  end

  def best_planet_for_facility
    candidates = Planet.seen_by(@squad).reject do |p|
      has_any_facility = Fleet.joins(:unit).where(planet: p, units: { type: 'Facility' }).exists?
      has_enemies      = Fleet.where(planet: p).where.not(squad: @squad).exists?
      next true if has_any_facility || has_enemies

      allied_fleets = Fleet.includes(:unit).where(planet: p, squad: @squad).to_a
      has_builder = allied_fleets.any?(&:builder?)
      has_escort  = allied_fleets.any? { |f| FIGHTER_TYPES.include?(f.type) || f.type == 'CapitalShip' }
      next true unless has_builder && has_escort

      if insane?
        local_power = combat_power(allied_fleets)
        neighbor_intel(p)[:enemy_power] > (local_power * 1.2)
      else
        false
      end
    end

    return nil if candidates.empty?

    candidates.max_by do |p|
      local_power = combat_power(Fleet.includes(:unit).where(planet: p, squad: @squad))
      p.credits.to_i + (local_power * 0.4)
    end
  end

  def best_planet_for_outpost
    candidates = allied_planets.reject do |p|
      has_outpost = Fleet.joins(:unit).where(planet: p, units: { type: 'Outpost' }).exists?
      has_enemies = Fleet.where(planet: p).where.not(squad: @squad).exists?
      next true if has_outpost || has_enemies

      allied_fleets = Fleet.includes(:unit).where(planet: p, squad: @squad).to_a
      has_builder = allied_fleets.any?(&:builder?)
      !has_builder
    end

    return nil if candidates.empty?

    candidates.max_by do |p|
      score = p.credits.to_i
      score += 500 if Fleet.joins(:unit).where(planet: p, squad: @squad, units: { type: 'Facility' }).exists?
      if insane? || hard?
        score += neighbor_intel(p)[:enemy_power] * 0.25
      end
      score
    end
  end

  # ==========================================================================
  # 3. GUARNIÇÃO TERRESTRE E EMBARQUE LOGÍSTICO
  # ==========================================================================
  def deploy_planet_ground_garrison!(planet)
    has_static = Fleet.joins(:unit).where(squad: @squad, planet: planet, units: { type: STATIC_ASSETS }).exists?
    return unless has_static

    ground_on_surface = Fleet.joins(:unit)
                             .where(squad: @squad, planet: planet, carrier_id: nil, units: { type: TROOP_TYPES })
                             .sum(:quantity)
    return if ground_on_surface >= 10

    embarked_troops = Fleet.includes(:unit, :carrier)
                           .where(squad: @squad, planet: planet)
                           .where.not(carrier_id: nil)
                           .select { |f| TROOP_TYPES.include?(f.type) && !f.in_production? && !f.blocked? }

    needed = 10 - ground_on_surface
    embarked_troops.each do |cargo|
      break if needed <= 0

      qty_to_unload = [needed, cargo.quantity.to_i].min
      next if qty_to_unload <= 0

      if qty_to_unload >= cargo.quantity.to_i
        cargo.update(carrier_id: nil)
      else
        unloaded = cargo.dup
        unloaded.update(quantity: qty_to_unload, carrier_id: nil)
        cargo.update(quantity: cargo.quantity.to_i - qty_to_unload)
      end
      needed -= qty_to_unload
    end
  end

  def embark_planet_forces!(planet)
    has_building_facility = has_constructing_facility?(planet)
    garrison, keep_qty = garrison_allocation(planet)

    all_carriers = Fleet.includes(:unit).where(squad: @squad, planet: planet, carrier_id: nil, destination_id: nil)
                        .reject { |f| STATIC_ASSETS.include?(f.type) || f.in_production? || f.blocked? }
                        .select { |f| f.available_capacity > 0 }

    return if all_carriers.empty?

    light_transports = all_carriers.select { |f| f.type == 'LightTransport' }
    heavy_carriers   = all_carriers.reject { |f| f.type == 'LightTransport' }
                                   .sort_by { |f| f.type == 'HeavyTransport' ? 0 : 1 }

    local_stationary = Fleet.includes(:unit).where(squad: @squad, planet: planet, carrier_id: nil, destination_id: nil)
                            .reject { |f| STATIC_ASSETS.include?(f.type) || f.in_production? || f.blocked? || !f.carriable }

    has_static = Fleet.joins(:unit).where(squad: @squad, planet: planet, units: { type: STATIC_ASSETS }).exists?
    ground_units = local_stationary.select { |f| TROOP_TYPES.include?(f.type) }
    ground_garrison = has_static ? ground_units.first : nil
    ground_keep = has_static ? 10 : 0
    troop_carriers = light_transports + heavy_carriers
    load_cargo_into_carriers(ground_units, troop_carriers, ground_garrison, ground_keep, false)

    warriors = local_stationary.select { |f| f.type == 'Warrior' }
    load_cargo_into_carriers(warriors, troop_carriers, garrison, keep_qty, has_building_facility)

    space_carriers = heavy_carriers + light_transports
    no_hd = local_stationary.select { |f| !f.can_hyperspace? && !TROOP_TYPES.include?(f.type) && f.type != 'Warrior' }
    load_cargo_into_carriers(no_hd, space_carriers, garrison, keep_qty, has_building_facility)

    fighters = local_stationary.select { |f| FIGHTER_TYPES.include?(f.type) }
    load_cargo_into_carriers(fighters, space_carriers, garrison, keep_qty, has_building_facility)
  end

  def load_cargo_into_carriers(cargo_list, carriers, garrison, keep_qty, has_building_facility)
    cargo_list.each do |cargo|
      cargo.reload
      reserved = if has_building_facility && garrison && cargo.id == garrison.id
                   cargo.quantity.to_i
                 elsif garrison && cargo.id == garrison.id
                   keep_qty
                 else
                   0
                 end

      available_to_load = cargo.quantity.to_i - reserved
      next if available_to_load <= 0

      unit_weight = cargo.unit.weight.to_i
      next if unit_weight <= 0

      carriers.each do |carrier|
        carrier.reload
        avail = carrier.available_capacity
        next if avail < unit_weight

        qty_to_load = [available_to_load, (avail / unit_weight).to_i].min
        next if qty_to_load <= 0

        ShipFleet.new(qty_to_load, cargo, carrier).embark!
        available_to_load -= qty_to_load
        break if available_to_load <= 0
      end
    end
  end

  # ==========================================================================
  # 4. ARMAMENTO / OGIVAS
  # ==========================================================================
  def arm!(fleet)
    return unless fleet.armable?
    return if fleet.in_production?
    return if fleet.armament_id.present?

    arm_chance = case @level
                 when 1 then 15
                 when 2 then 30
                 when 3 then 45
                 when 4 then 60
                 else 0
                 end
    return if rand(1..100) > arm_chance

    armaments = Unit.allowed_for(@squad.faction.name)
                    .where(type: 'Armament')
                    .where('credits <= ?', @squad.credits)
                    .to_a
    return if armaments.empty?

    pool = if PT_ARMED_TYPES.include?(fleet.type)
             armaments.select { |a| pt_armament?(a) }
           else
             armaments.select { |a| cm_armament?(a) }
           end

    return if pool.empty?

    armament = @level >= 3 ? pool.max_by { |a| a.credits.to_i } : pool.sample
    return unless armament

    debited = @squad.respond_to?(:debit_resources) ? @squad.debit_resources(armament.credits) : @squad.debit_credits(armament.credits)
    fleet.update(armament: armament) if debited
  end

  def pt_armament?(unit)
    label = "#{unit.name} #{unit.try(:acronym)}".upcase
    label.include?('PT') || label.include?('PROTON')
  end

  def cm_armament?(unit)
    label = "#{unit.name} #{unit.try(:acronym)}".upcase
    (label.include?('CM') || label.include?('CONCUSSION')) && !pt_armament?(unit)
  end

  # ==========================================================================
  # 5. FORMAÇÃO DE TASK FORCES E MOVIMENTAÇÃO TÁTICA POR NÍVEL
  # ==========================================================================
  def dispatch_task_forces!(planet)
    movable_fleets = Fleet.includes(:unit).where(squad: @squad, planet: planet, carrier_id: nil, destination_id: nil)
                          .select(&:movable?)
    return if movable_fleets.empty?

    neighbors = Route.in_range_for(planet).to_a
    return if neighbors.empty?

    # Nível 1 (Easy): passeia aleatoriamente
    if easy?
      dispatch_easy_roaming!(movable_fleets, neighbors)
      return
    end

    intel = insane? ? neighbor_intel(planet) : { enemy_power: 0, threats_by_planet: {} }
    total_local_power = combat_power(movable_fleets)

    # Nível 4 (Insane): recua se em planeta sem ativo crítico e em desvantagem
    if insane? && !has_critical_asset?(planet) && intel[:enemy_power] > (total_local_power * 1.15)
      safe_allies = neighbors.select { |n| Fleet.where(planet: n, squad: @squad).exists? && neighbor_intel(n)[:enemy_power] < total_local_power }
      if safe_allies.any?
        retreat_dest = safe_allies.first
        movable_fleets.each do |f|
          next unless Route.in_range_for(f).include?(retreat_dest)
          MoveFleet.new(f, f.quantity, retreat_dest).order!
        end
        return
      end
    end

    has_building_facility = has_constructing_facility?(planet)
    garrison, keep_qty = garrison_allocation(planet)

    if has_building_facility && garrison && movable_fleets.size == 1 && movable_fleets.first.id == garrison.id
      return
    end

    traveling_orders = []
    movable_fleets.each do |f|
      next if f.type == 'LightTransport' && f.cargo.empty?

      if garrison && f.id == garrison.id && f.cargo.empty?
        retained = has_building_facility ? [(f.quantity.to_i / 2.0).ceil, keep_qty].max : keep_qty
        send_qty = f.quantity.to_i - retained
        traveling_orders << { fleet: f, qty: send_qty } if send_qty > 0
      else
        traveling_orders << { fleet: f, qty: f.quantity.to_i }
      end
    end

    if has_critical_asset?(planet) && garrison.nil? && traveling_orders.size >= 2
      smallest_fighter = traveling_orders.select { |o| FIGHTER_TYPES.include?(o[:fleet].type) }
                                         .min_by { |o| combat_power([o[:fleet]]) }
      traveling_orders.delete(smallest_fighter) if smallest_fighter && smallest_fighter[:fleet].cargo.empty?
    end

    return if traveling_orders.empty?

    task_forces = build_cohesive_task_forces(traveling_orders)

    task_forces.each do |tf|
      tf_power = tf.sum { |o| combat_power([o[:fleet]]) }
      destination = choose_destination_for_tf(tf, neighbors, tf_power, intel)
      next unless destination

      tf.each do |order|
        allowed_for_fleet = Route.in_range_for(order[:fleet]).to_a
        next unless allowed_for_fleet.include?(destination)

        MoveFleet.new(order[:fleet], order[:qty], destination).order!
      end
    end
  end

  def dispatch_easy_roaming!(movable_fleets, _neighbors)
    planet = movable_fleets.first&.planet
    protected_fleet_id = nil
    if planet && has_critical_asset?(planet)
      garrison, _keep_qty = garrison_allocation(planet)
      protected_fleet_id = garrison&.id || movable_fleets.min_by { |f| combat_power([f]) }&.id
    end

    movable_fleets.each do |f|
      next if protected_fleet_id && f.id == protected_fleet_id
      next if rand(1..100) > 65

      valid = Route.in_range_for(f).to_a
      next if valid.empty?

      qty = f.quantity.to_i > 1 ? rand(1..f.quantity.to_i) : 1
      MoveFleet.new(f, qty, valid.sample).order!
    end
  end

  def build_cohesive_task_forces(orders)
    capitals   = orders.select { |o| o[:fleet].type == 'CapitalShip' }
    transports = orders.select { |o| TRANSPORT_TYPES.include?(o[:fleet].type) }
    fighters   = orders.select { |o| FIGHTER_TYPES.include?(o[:fleet].type) }
    others     = orders - capitals - transports - fighters

    forces = []

    capitals.each do |cap_order|
      cap = cap_order[:fleet]
      has_fighter_cargo = cap.cargo.any? { |c| FIGHTER_TYPES.include?(c.type) }
      escort = fighters.shift

      next if !has_fighter_cargo && escort.nil?

      group = [cap_order]
      group << escort if escort
      group << transports.shift if transports.any?
      forces << group
    end

    transports.each do |tr_order|
      group = [tr_order]
      group << fighters.shift if fighters.any?
      forces << group
    end

    (fighters + others).each_slice(2) do |slice|
      forces << slice
    end

    forces
  end

  def choose_destination_for_tf(tf, _neighbors, tf_power, intel)
    leader = tf.first[:fleet]
    leader_neighbors = Route.in_range_for(leader).to_a
    return nil if leader_neighbors.empty?

    shared_neighbors = tf.map { |o| Route.in_range_for(o[:fleet]).to_a }.reduce(:&)
    valid_neighbors = shared_neighbors.present? ? shared_neighbors : leader_neighbors

    options = valid_neighbors.reject { |p| @targeted_planets.include?(p) }
    options = valid_neighbors if options.empty?

    enemy_planets       = options.select { |p| Fleet.where(planet: p).where.not(squad: @squad).exists? }
    neutral_planets     = options.reject { |p| Fleet.where(planet: p).exists? }
    allied_planets_opts = options - enemy_planets - neutral_planets

    threats_map = intel[:threats_by_planet] || {}

    target = if insane?
               viable_enemies = enemy_planets.select do |p|
                 threat = threats_map[p.id] || combat_power(Fleet.includes(:unit).where(planet: p).where.not(squad: @squad))
                 tf_power >= (threat * 1.1)
               end
               if viable_enemies.any?
                 viable_enemies.max_by { |p| p.credits.to_i + (threats_map[p.id].to_i * 0.2) }
               elsif neutral_planets.any?
                 neutral_planets.max_by { |p| p.credits.to_i }
               elsif allied_planets_opts.any?
                 allied_planets_opts.max_by { |p| neighbor_intel(p)[:enemy_power] }
               end
             elsif hard?
               if enemy_planets.any?
                 critical_enemies = enemy_planets.select do |p|
                   Fleet.joins(:unit).where(planet: p, units: { type: CRITICAL_ASSETS }).where.not(squad: @squad).exists?
                 end
                 pool = critical_enemies.presence || enemy_planets
                 pool.min_by { |p| threats_map[p.id] || combat_power(Fleet.includes(:unit).where(planet: p).where.not(squad: @squad)) }
               elsif neutral_planets.any?
                 neutral_planets.max_by { |p| p.credits.to_i }
               elsif allied_planets_opts.any?
                 allied_planets_opts.max_by { |p| neighbor_intel(p)[:enemy_power] }
               end
             else
               if neutral_planets.any? && (enemy_planets.empty? || rand(1..10) <= 6)
                 neutral_planets.max_by { |p| p.credits.to_i }
               elsif enemy_planets.any?
                 priority_targets = enemy_planets.select do |p|
                   Fleet.joins(:unit).where(planet: p, units: { type: CRITICAL_ASSETS }).where.not(squad: @squad).exists?
                 end
                 (priority_targets.presence || enemy_planets).sample
               else
                 allied_planets_opts.sample
               end
             end

    target ||= (neutral_planets + enemy_planets + allied_planets_opts).sample
    @targeted_planets << target if target
    target
  end

  # ==========================================================================
  # GUARNIÇÃO & RECONHECIMENTO DE VIZINHOS
  # ==========================================================================
  def has_critical_asset?(planet)
    Fleet.joins(:unit).where(squad: @squad, planet: planet, units: { type: CRITICAL_ASSETS }).exists?
  end

  def has_constructing_facility?(planet)
    Fleet.joins(:unit)
         .where(squad: @squad, planet: planet, units: { type: 'Facility' })
         .where('ready_in > 0')
         .exists?
  end

  def garrison_allocation(planet)
    return [nil, 0] unless has_critical_asset?(planet)

    candidates = Fleet.includes(:unit)
                      .where(squad: @squad, planet: planet, carrier_id: nil, destination_id: nil)
                      .reject { |f| CRITICAL_ASSETS.include?(f.type) || TROOP_TYPES.include?(f.type) || f.cargo.any? || f.blocked? }

    return [nil, 0] if candidates.empty?

    fighters = candidates.select { |f| FIGHTER_TYPES.include?(f.type) }
    pool = fighters.any? ? fighters : candidates
    chosen = pool.min_by { |f| combat_power([f]) }

    other_escorts = candidates.reject { |f| f.id == chosen.id }
    keep_qty = other_escorts.any? ? chosen.quantity : [2, chosen.quantity].min

    [chosen, keep_qty]
  end

  def neighbor_intel(planet)
    neighbors = Route.in_range_for(planet).to_a
    threats_by_planet = {}
    total_enemy_power = 0
    enemy_capitals = 0
    enemy_fighters = 0
    neutral_credits = 0

    neighbors.each do |n|
      enemies_here     = Fleet.includes(:unit).where(planet: n).where.not(squad: @squad).to_a
      enemies_incoming = Fleet.includes(:unit).where(destination_id: n.id).where.not(squad: @squad).to_a
      combined = (enemies_here + enemies_incoming).uniq

      if combined.any?
        pwr = combat_power(combined)
        threats_by_planet[n.id] = pwr
        total_enemy_power += pwr
        enemy_capitals += combined.count { |f| f.type == 'CapitalShip' }
        enemy_fighters += combined.sum { |f| FIGHTER_TYPES.include?(f.type) ? f.quantity.to_i : 0 }
      elsif !Fleet.where(planet: n).exists?
        neutral_credits += n.credits.to_i
      end
    end

    {
      enemy_power: total_enemy_power,
      enemy_capitals: enemy_capitals,
      enemy_fighters: enemy_fighters,
      neutral_credits: neutral_credits,
      threats_by_planet: threats_by_planet
    }
  end

  def combat_power(fleets)
    fleets.sum do |f|
      u = f.unit
      next 0 if STATIC_ASSETS.include?(u.type)

      cargo_power = f.cargo.any? ? combat_power(f.cargo) : 0
      unit_score = u.shield.to_i +
                   u.hull.to_i +
                   (u.laser_attack.to_i * 6) +
                   (u.ion_attack.to_i * 5) +
                   (u.ordnance_attack.to_i * 7) +
                   u.credits.to_i

      (unit_score * f.quantity.to_i) + cargo_power
    end
  end
end