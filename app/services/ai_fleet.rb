class AiFleet
  FIGHTER_TYPES   = %w[Fighter Interceptor Bomber].freeze
  TRANSPORT_TYPES = %w[LightTransport HeavyTransport].freeze
  GROUND_TYPES    = %w[Infantry Artillery Warrior].freeze
  TROOP_TYPES     = %w[Infantry Artillery].freeze
  CRITICAL_ASSETS = %w[Facility CapitalShip].freeze
  PT_ARMED_TYPES  = %w[Bomber LightTransport].freeze

  # Proporção alvo da frota espacial (níveis Medium / Hard / Insane)
  # LightTransport tem peso reduzido por não ser agrupável e atuar como transporte leve de tropas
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

    # 1. PRODUÇÃO NOS ESTALEIROS (FACILITIES PRONTAS)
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

      arm_reserve = easy? ? 0 : (@squad.credits * 0.12).floor
      usable_credits = [@squad.credits - arm_reserve, 0].max
      budget_per_facility = usable_credits / ordered_facilities.count

      ordered_facilities.each do |facility|
        produce_at!(facility, budget_per_facility)
      end
    end

    organize_planets!

    # 2. EXPANSÃO ECONÔMICA: CONSTRUIR NOVA FACILITY (Apenas Medium, Hard e Insane)
    unless easy?
      expansion_ratio = medium? ? 0.35 : 0.45
      expansion_threshold = [(@setup&.initial_credits.to_i * expansion_ratio), 1500].max
      build_facility! if @squad.credits >= expansion_threshold
      organize_planets!
    end

    # 3. GUARNIÇÃO TERRESTRE E EMBARQUE LOGÍSTICO
    allied_planets.each do |planet|
      deploy_planet_ground_garrison!(planet) unless easy?
      embark_planet_forces!(planet)
    end

    organize_planets!

    # 4. EQUIPAR OGIVAS / ARMAMENTOS (Apenas Medium, Hard e Insane)
    unless easy?
      squad_fleets.each { |fleet| arm!(fleet) }
    end

    # 5. FORMAÇÃO DE TASK FORCES E MOVIMENTAÇÃO TÁTICA
    allied_planets.each do |planet|
      dispatch_task_forces!(planet)
    end
  ensure
    mark_squad_ready!
  end

  # Gera o texto de estratégia específico do planeta conforme o nível da IA (1..4)
  def compose_battle_strategy(planet, my_results, enemy_results)
    # Nível 1 (Easy): apenas passeia pelo mapa sem objetivo tático específico
    return nil if easy?

    has_ground_forces  = my_results.any? { |r| GROUND_TYPES.include?(r.unit&.type) }
    has_warriors       = my_results.any? { |r| r.unit&.type == 'Warrior' }
    has_non_groupables = my_results.any? { |r| r.unit && !r.unit.groupable? }
    has_capitals       = my_results.any? { |r| r.unit&.type == 'CapitalShip' }

    enemy_facilities   = enemy_results.select { |r| r.unit&.type == 'Facility' }
    enemy_capitals     = enemy_results.select { |r| r.unit&.type == 'CapitalShip' }
    enemy_fighters     = enemy_results.select { |r| FIGHTER_TYPES.include?(r.unit&.type) }

    directives = []

    if medium?
      # Nível 2 (Medium): captura/sabota CapitalShips e Facilities, demais lutam; recua se perder 100% do shield
      if has_ground_forces || has_warriors
        directives << 'Unidades terrestres e Warriors desembarcam/invadem para tentar capturar ou sabotar/bloquear Capital Ships e Facilities inimigas.'
      end
      if has_capitals && enemy_facilities.any? && !has_ground_forces
        directives << 'Manter cerco e bloquear a Facility inimiga após neutralizar a escolta orbital.'
      end
      directives << 'As demais naves e unidades engajam os inimigos correspondentes de seu domínio.'
      if has_non_groupables
        directives << 'Unidades não agrupáveis devem tentar fuga tática caso percam 100% do shield.'
      end
    else
      # Níveis 3 (Hard) e 4 (Insane): 100% agressivo, nunca captura, foco total em destruir tudo
      directives << 'Combate total até a aniquilação completa das forças inimigas. Nunca tentar capturar unidades ou instalações; o objetivo é destruir tudo.'
      if enemy_facilities.any?
        directives << 'Concentrar poder de fogo pesado e ordens de demolição para destruir completamente a Facility inimiga.'
      elsif enemy_capitals.any?
        directives << 'Priorizar a destruição das Capital Ships inimigas com bombardeio concentrado enquanto os caças eliminam a escolta.'
      elsif enemy_fighters.any?
        directives << 'Engajar e destruir todos os caças e transportes inimigos sem recuar.'
      end
      if has_ground_forces || has_warriors
        directives << 'Tropas terrestres e Warriors avançam para eliminar toda resistência em solo e demolir estruturas.'
      end
      if insane?
        directives << 'Aproveitar superioridade tática e coordenar fogo focado nos alvos mais perigosos primeiro.'
      end
    end

    directives.join(' ')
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

  # ==========================================================================
  # 1. PRODUÇÃO PROPORCIONAL NOS ESTALEIROS (FACILITIES)
  # ==========================================================================
  def produce_at!(facility, available_budget)
    planet = facility.planet
    budget = available_budget.to_i
    return if budget <= 0

    # Passo 0 (Todos os níveis): Recrutar os 2 Warriors da facção (1 de cada modelo), apenas se não estiverem vivos
    budget = recruit_missing_warriors(budget, planet, facility)
    return if budget <= 0

    local_fleets     = Fleet.includes(:unit).where(squad: @squad, planet: planet).to_a
    local_capitals   = local_fleets.select { |f| f.type == 'CapitalShip' }.sum(&:quantity)
    local_fighters   = local_fleets.select { |f| FIGHTER_TYPES.include?(f.type) }.sum(&:quantity)
    local_transports = local_fleets.select { |f| TRANSPORT_TYPES.include?(f.type) }.sum(&:quantity)
    local_ground     = local_fleets.select { |f| TROOP_TYPES.include?(f.type) }.sum(&:quantity)

    intel = insane? ? neighbor_intel(planet) : {}

    # Passo A: Garante escolta mínima de 2 Fighters para proteger a Facility e CapitalShips
    if local_fighters < 2
      budget = buy_unit_type(budget, planet, facility, 'Fighter', max_qty: 2 - local_fighters, intel: intel)
    end

    # Passo B: Garante 1 transporte leve e guarnição terrestre básica para movimentar tropas
    if local_transports.zero? && budget >= 200
      new_budget = buy_unit_type(budget, planet, facility, 'LightTransport', max_qty: 1, intel: intel)
      if new_budget < budget
        budget = new_budget
        local_transports += 1
      end
    end

    if local_ground < 10 && budget >= 50
      budget = buy_unit_type(budget, planet, facility, 'Infantry', max_qty: 10 - local_ground, intel: intel)
    end

    # Passo C: Produz seguindo o balanço de tipos (sem variar o modelo dentro do mesmo type)
    4.times do
      break if budget <= 0

      ranked_types = ranked_unit_types_by_deficit(local_capitals, local_transports, intel)
      purchased_in_cycle = false

      ranked_types.each do |unit_type|
        next if unit_type == 'CapitalShip' && local_capitals >= 1
        next if unit_type == 'LightTransport' && local_transports >= 2

        max_batch = case unit_type
                    when 'CapitalShip', 'LightTransport' then 1
                    when 'Infantry'                      then 10
                    when 'Artillery'                     then 3
                    else easy? ? 2 : 3
                    end

        new_budget = buy_unit_type(budget, planet, facility, unit_type, max_qty: max_batch, intel: intel)

        if new_budget < budget
          budget = new_budget
          local_capitals   += 1 if unit_type == 'CapitalShip'
          local_transports += 1 if unit_type == 'LightTransport'
          purchased_in_cycle = true
          break
        end
      end

      break unless purchased_in_cycle
    end
  end

  # Cada Squad tem até 2 Warriors (1 de cada modelo da facção). Só compra se algum não estiver vivo.
  def recruit_missing_warriors(budget, planet, facility)
    faction_warriors = Unit.allowed_for(@squad.faction.name).where(type: 'Warrior').to_a
    return budget if faction_warriors.empty?

    alive_warrior_unit_ids = Fleet.joins(:unit)
                                  .where(squad: @squad, units: { type: 'Warrior' })
                                  .where('fleets.quantity > 0')
                                  .pluck(:unit_id)

    faction_warriors.each do |warrior_unit|
      next if alive_warrior_unit_ids.include?(warrior_unit.id)

      cost = warrior_unit.credits.to_i
      next if cost <= 0 || budget < cost

      BuildFleet.new(1, warrior_unit, @squad, planet, facility).build!
      budget -= cost
    end

    budget
  end

  def ranked_unit_types_by_deficit(local_capitals, local_transports, intel)
    all_units = squad_fleets.reject { |f| %w[Facility Warrior].include?(f.type) }
    total_qty = all_units.sum(&:quantity).to_f

    ratios = BASE_SPACE_RATIOS.dup
    # Inclui proporção terrestre (Infantry e Artillery) para povoar planetas e realizar capturas/demolições
    ratios['Infantry']  = 0.25
    ratios['Artillery'] = 0.08

    if medium?
      # Medium tem perfil expansionista e constrói mais CapitalShips
      ratios['CapitalShip'] += 0.10
      ratios['Fighter']     -= 0.10
    elsif hard? || insane?
      # Hard e Insane focam em poder de fogo ofensivo (Bombers, Fighters, CapitalShips)
      ratios['Bomber']         += 0.08
      ratios['Fighter']        += 0.05
      ratios['Infantry']       -= 0.10
      ratios['LightTransport'] -= 0.03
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

    # Normaliza pesos
    sum_weights = ratios.values.sum.to_f
    ratios.transform_values! { |v| [v, 0.02].max / sum_weights }

    if total_qty < 5
      return %w[Fighter LightTransport Infantry Interceptor Bomber Artillery CapitalShip]
    end

    ratios.keys.sort_by do |type|
      next 999 if type == 'CapitalShip' && local_capitals >= 1
      next 999 if type == 'LightTransport' && local_transports >= 2

      current_qty   = all_units.select { |f| f.type == type }.sum(&:quantity)
      current_ratio = current_qty / total_qty
      -(ratios[type] - current_ratio)
    end
  end

  # Opção B: Pode comprar 1 ou mais unidades de cada type, mas NUNCA varia o modelo (unit_id) dentro do mesmo type
  def buy_unit_type(budget, planet, facility, unit_type, max_qty: 3, intel: {})
    existing_unit_id = Fleet.joins(:unit)
                            .where(squad: @squad, units: { type: unit_type })
                            .where('fleets.quantity > 0')
                            .pick(:unit_id)

    scope = Unit.allowed_for(@squad.faction.name)
                .where(type: unit_type)
                .where('credits <= ?', budget)

    if existing_unit_id.present?
      # Mantém estritamente o mesmo modelo já utilizado pelo esquadrão para este type
      scope = scope.where(id: existing_unit_id)
    end

    return budget if scope.empty?

    chosen = select_best_unit(scope, intel)
    return budget if chosen.nil? || chosen.credits.to_i <= 0

    affordable_qty = (budget / chosen.credits).to_i
    qty = [affordable_qty, max_qty].min
    return budget if qty <= 0

    BuildFleet.new(qty, chosen, @squad, planet, facility).build!
    budget - (qty * chosen.credits)
  end

  def select_best_unit(scope, intel)
    return scope.sample if easy?
    return scope.order(credits: :asc).first if medium? && scope.first&.type == 'Infantry'

    if insane? && intel.present?
      return scope.max_by do |u|
        score = u.credits.to_f
        score += u.ordnance_attack.to_i * 12 if intel[:enemy_capitals].to_i > 0
        score += u.laser_attack.to_i * 10    if intel[:enemy_fighters].to_i > 0
        score += u.siege_power.to_i * 10
        score += u.capacity.to_i * 5
        score += u.hyperdrive.to_i * 35
        score
      end
    end

    scope.order(credits: :desc).first
  end

  # ==========================================================================
  # 2. EXPANSÃO ECONÔMICA (MÁX. 1 FACILITY POR PLANETA)
  # ==========================================================================
  def build_facility!
    max_budget = @squad.credits * 0.75
    available_facilities = Unit.allowed_for(@squad.faction.name)
                               .where(type: 'Facility')
                               .where('credits <= ?', max_budget)
    return if available_facilities.empty?

    facility_unit = available_facilities.order(credits: :desc).first
    planet = best_planet_for_facility
    return if facility_unit.nil? || planet.nil?

    BuildFleet.new(1, facility_unit, @squad, planet).build!
    GroupFleet.new(planet).group!
  end

  def best_planet_for_facility
    candidates = Planet.seen_by(@squad).reject do |p|
      has_any_facility = Fleet.joins(:unit).where(planet: p, units: { type: 'Facility' }).exists?
      has_enemies      = Fleet.where(planet: p).where.not(squad: @squad).exists?
      next true if has_any_facility || has_enemies

      # Regra 5: Nunca construir Facility em planeta sem escolta aliada presente
      allied_fleets = Fleet.includes(:unit).where(planet: p, squad: @squad).to_a
      has_escort = allied_fleets.any? { |f| FIGHTER_TYPES.include?(f.type) || f.type == 'CapitalShip' }
      next true unless has_escort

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

  # ==========================================================================
  # 3. GUARNIÇÃO TERRESTRE E EMBARQUE LOGÍSTICO
  # ==========================================================================
  # Desembarca tropas terrestres para povoar planetas próprios e defender Facilities
  def deploy_planet_ground_garrison!(planet)
    has_facility = Fleet.joins(:unit).where(squad: @squad, planet: planet, units: { type: 'Facility' }).exists?
    return unless has_facility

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
                        .reject { |f| f.type == 'Facility' || f.in_production? || f.blocked? }
                        .select { |f| f.available_capacity > 0 }

    return if all_carriers.empty?

    light_transports = all_carriers.select { |f| f.type == 'LightTransport' }
    heavy_carriers   = all_carriers.reject { |f| f.type == 'LightTransport' }
                                   .sort_by { |f| f.type == 'HeavyTransport' ? 0 : 1 }

    local_stationary = Fleet.includes(:unit).where(squad: @squad, planet: planet, carrier_id: nil, destination_id: nil)
                            .reject { |f| f.in_production? || f.blocked? || !f.carriable }

    # 1º: Tropas terrestres e Warriors vão prioritariamente nos LightTransports (função dedicada de transporte leve)
    has_facility = Fleet.joins(:unit).where(squad: @squad, planet: planet, units: { type: 'Facility' }).exists?
    ground_units = local_stationary.select { |f| TROOP_TYPES.include?(f.type) }
    ground_garrison = has_facility ? ground_units.first : nil
    ground_keep = has_facility ? 10 : 0
    troop_carriers = light_transports + heavy_carriers
    load_cargo_into_carriers(ground_units, troop_carriers, ground_garrison, ground_keep, false)

    warriors = local_stationary.select { |f| f.type == 'Warrior' }
    load_cargo_into_carriers(warriors, troop_carriers, garrison, keep_qty, has_building_facility)

    # 2º: Unidades espaciais sem salto (hyperdrive < 1) vão preferencialmente em CapitalShips/HeavyTransports
    space_carriers = heavy_carriers + light_transports
    no_hd = local_stationary.select { |f| !f.can_hyperspace? && !TROOP_TYPES.include?(f.type) && f.type != 'Warrior' }
    load_cargo_into_carriers(no_hd, space_carriers, garrison, keep_qty, has_building_facility)

    # 3º: Caças (incluindo os sem free_jump) usam os hangares de CapitalShips/HeavyTransports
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

    if @squad.debit_credits(armament.credits)
      fleet.update(armament: armament)
    end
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

    # Nível 1 (Easy): apenas passeia aleatoriamente pelo mapa sem objetivo
    if easy?
      dispatch_easy_roaming!(movable_fleets, neighbors)
      return
    end

    intel = insane? ? neighbor_intel(planet) : { enemy_power: 0, threats_by_planet: {} }
    total_local_power = combat_power(movable_fleets)

    # Insane: se estiver em planeta sem Facility e em inferioridade numérica perante vizinho, recua para aliado seguro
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

    # Regra 5: Nunca deixa uma Facility sozinha sem escolta
    if has_building_facility && garrison && movable_fleets.size == 1 && movable_fleets.first.id == garrison.id
      return
    end

    traveling_orders = []
    movable_fleets.each do |f|
      # LightTransport sem tropas embarcadas permanece no planeta como transporte de reserva
      next if f.type == 'LightTransport' && f.cargo.empty?

      if garrison && f.id == garrison.id && f.cargo.empty?
        retained = has_building_facility ? [(f.quantity.to_i / 2.0).ceil, keep_qty].max : keep_qty
        send_qty = f.quantity.to_i - retained
        traveling_orders << { fleet: f, qty: send_qty } if send_qty > 0
      else
        traveling_orders << { fleet: f, qty: f.quantity.to_i }
      end
    end

    # Garante sempre uma escolta remanescente se houver Facility no planeta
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

  def dispatch_easy_roaming!(movable_fleets, neighbors)
    movable_fleets.each do |f|
      next if rand(1..100) > 65

      valid = Route.in_range_for(f).to_a
      next if valid.empty?

      qty = f.quantity.to_i > 1 ? rand(1..f.quantity.to_i) : 1
      MoveFleet.new(f, qty, valid.sample).order!
    end
  end

  # Regra 5: CapitalShips nunca viajam sozinhas; sempre recebem escolta de caças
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

      # Se a CapitalShip não tem caças embarcados nem escolta externa disponível, ela não sai sozinha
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

  def choose_destination_for_tf(tf, neighbors, tf_power, intel)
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
               # Nível 4 (Insane): Sabe exato poder das frotas inimigas adjacentes e ataca onde vence com margem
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
               # Nível 3 (Hard): 100% agressivo, prioriza combate contra inimigos
               if enemy_planets.any?
                 enemy_planets.sample
               elsif neutral_planets.any?
                 neutral_planets.max_by { |p| p.credits.to_i }
               else
                 allied_planets_opts.sample
               end
             else
               # Nível 2 (Medium): Expansionista, prioriza planetas neutros ricos e alvos com Facility/CapitalShip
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
    keep_qty = if has_constructing_facility?(planet)
                 other_escorts.any? ? chosen.quantity : [2, chosen.quantity].min
               else
                 other_escorts.any? ? chosen.quantity : [2, chosen.quantity].min
               end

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
      next 0 if u.type == 'Facility'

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