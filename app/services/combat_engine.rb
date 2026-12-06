# frozen_string_literal: true

# ==============================================================================
# MOTOR DE COMBATE TÁTICO EM MEMÓRIA — XWSG
# ==============================================================================
class CombatEngine
  HEAVY_TYPES        = %w[CapitalShip Facility Artillery].freeze
  SPACE_TYPES        = %w[Facility CapitalShip LightTransport Interceptor Fighter Bomber].freeze
  MOBILE_SPACE_TYPES = %w[CapitalShip LightTransport Interceptor Fighter Bomber].freeze
  GROUND_TYPES       = %w[Warrior Infantry Artillery].freeze
  ALL_COMBAT_TYPES   = (SPACE_TYPES + GROUND_TYPES).uniq.freeze

  ANTI_CAPITAL_TYPES = %w[Bomber CapitalShip Facility].freeze
  CAPTURABLE_TYPES   = %w[Facility CapitalShip].freeze

  MAX_HEAVY_WAVE   = 5
  MAX_LIGHT_WAVE   = 15
  REINFORCE_RATIO  = 0.70
  MAX_VOLLEYS      = 500

  LASER_BASE_MULT    = 5.0
  ION_BASE_MULT      = 6.5
  ORDNANCE_BASE_MULT = 12.0

  VALID_ION_MODES        = %w[destroy disable].freeze
  VALID_POST_SPACE       = %w[none block capture].freeze
  VALID_WARRIOR_FOCUS    = %w[all embarked ground].freeze
  VALID_RETREAT_POLICIES = %w[standard immediate on_loss_threshold fight_to_death].freeze

  TARGET_FOCAL_GROUPS = {
    'Interceptor' => [
      %w[Fighter Bomber Interceptor],
      %w[LightTransport],
      %w[CapitalShip Facility]
    ],
    'Fighter' => [
      %w[Fighter Interceptor Bomber LightTransport],
      %w[CapitalShip Facility]
    ],
    'LightTransport' => [
      %w[Fighter Interceptor Bomber LightTransport],
      %w[CapitalShip Facility]
    ],
    'Bomber' => [
      %w[CapitalShip Facility],
      %w[LightTransport Fighter Interceptor Bomber]
    ],
    'CapitalShip' => [
      %w[CapitalShip Facility],
      %w[Bomber LightTransport],
      %w[Fighter Interceptor]
    ],
    'Facility' => [
      %w[CapitalShip Facility],
      %w[Bomber LightTransport],
      %w[Fighter Interceptor]
    ],
    'Warrior' => [
      %w[Warrior],
      %w[Artillery Infantry]
    ],
    'Infantry' => [
      %w[Infantry Artillery],
      %w[Warrior]
    ],
    'Artillery' => [
      %w[Infantry Artillery],
      %w[Warrior]
    ]
  }.freeze

  Combatant = Struct.new(
    :uid, :result_id, :squad_id, :unit_id, :unit_name, :acronym, :type, :terrain,
    :groupable, :can_flee, :blocked, :in_production, :carrier_result_id,
    :shield, :max_shield, :hull, :max_hull, :level,
    :laser_attack, :ion_attack, :ordnance_attack, :has_countermeasure,
    :ordnance_charges, :maneuverability, :speed, :acceleration,
    :armor_class, :morale, :siege_power, :force_power, :command_bonus, :rank,
    :faction_name, :state, :captor_id, :volleys_under_fire, :in_active_wave,
    keyword_init: true
  ) do
    def alive?
      state == :alive
    end

    def active_combatant?
      alive? && !blocked && !in_production
    end

    def capturable_or_blockable?
      CAPTURABLE_TYPES.include?(type)
    end

    def mobile_space_ship?
      MOBILE_SPACE_TYPES.include?(type)
    end

    def heavy?
      HEAVY_TYPES.include?(type)
    end

    def wave_cap
      heavy? ? MAX_HEAVY_WAVE : MAX_LIGHT_WAVE
    end

    def hp_total
      shield.to_f + hull.to_f
    end
  end

  def initialize(round, directives_by_planet: {})
    @round = round
    @directives_by_planet = directives_by_planet || {}
  end

  def simulate!
    return false unless @round

    all_results = Result.unscoped
                        .where(round: @round)
                        .includes(:unit, :squad, :planet, :captor, :carrier, :armament, :fleet)
                        .order(planet_id: :asc, squad_id: :asc, id: :asc)
                        .to_a
    return true if all_results.empty?

    manual_domains = compute_manual_domains(all_results)

    all_results.group_by(&:planet).each do |planet, planet_results|
      flags = manual_domains[planet&.id]
      next if flags[:space] && flags[:ground]

      simulate_planet!(planet, planet_results, flags)
    end

    true
  end

  private

  def simulate_planet!(planet, planet_results, manual_flags)
    distance_km = parse_distance_km(planet_results.first&.description)
    raw_directives = @directives_by_planet[planet&.id] || []
    directives = sanitize_directives(raw_directives, planet_results)

    combatants = expand_combatants(planet_results)

    unless manual_flags[:ground]
      resolve_stage_0_warriors!(combatants, directives, distance_km)
    end

    unless manual_flags[:space]
      resolve_stage_1_space!(combatants, directives, distance_km, ground_locked: manual_flags[:ground])
      resolve_warrior_infiltration_captures!(combatants, directives, distance_km) unless manual_flags[:ground]
    end

    unless manual_flags[:ground]
      resolve_stage_2_ground!(combatants, directives, distance_km)
    end

    consolidate_results!(planet_results, combatants, manual_flags)
  end

  # ----------------------------------------------------------------------------
  # EXPANSÃO E SANITIZAÇÃO DE DIRETIVAS (TRAVAS ANTI-INJECTION)
  # ----------------------------------------------------------------------------

  def expand_combatants(planet_results)
    list = []
    uid_seq = 0

    planet_results.each do |res|
      unit = res.unit
      next unless unit

      terrain   = normalized_terrain(unit)
      groupable = !!unit.groupable?
      in_prod   = res.in_production?
      can_flee  = res.movable? && !in_prod
      arm       = res.armament

      eff_ordnance = arm && arm.ordnance_attack.to_i > 0 ? arm.ordnance_attack.to_i : unit.ordnance_attack.to_i
      has_ct       = arm&.acronym.to_s.include?('Ct') || arm&.description.to_s.include?('Counter')
      count        = groupable ? res.quantity.to_i : [res.quantity.to_i, 1].min

      initial_blocked = CAPTURABLE_TYPES.include?(unit.type) ? !!res.blocked? : false

      db_shield = res.shield
      db_hull   = res.hull
      uninitialized_hp = db_shield.to_i <= 0 && db_hull.to_i <= 0 && res.blasted.to_i <= 0

      cur_shield = if groupable || uninitialized_hp
                     unit.shield.to_i
                   else
                     db_shield.nil? ? unit.shield.to_i : db_shield.to_i
                   end

      cur_hull = if groupable || uninitialized_hp
                   unit.hull.to_i
                 else
                   db_hull.nil? ? unit.hull.to_i : db_hull.to_i
                 end

      count.times do
        uid_seq += 1

        list << Combatant.new(
          uid: uid_seq,
          result_id: res.id,
          squad_id: res.squad_id,
          unit_id: unit.id,
          unit_name: unit.name,
          acronym: unit.acronym,
          type: unit.type,
          terrain: terrain,
          groupable: groupable,
          can_flee: can_flee,
          blocked: initial_blocked,
          in_production: in_prod,
          carrier_result_id: res.carrier_id,
          shield: cur_shield,
          max_shield: [unit.shield.to_i, cur_shield].max,
          hull: cur_hull,
          max_hull: [unit.hull.to_i, cur_hull].max,
          level: [res.level.to_i, 1].max,
          laser_attack: unit.laser_attack.to_i,
          ion_attack: unit.ion_attack.to_i,
          ordnance_attack: eff_ordnance,
          has_countermeasure: has_ct,
          ordnance_charges: eff_ordnance > 0 ? 1 : 0,
          maneuverability: unit.maneuverability.to_i,
          speed: unit.speed.to_i,
          acceleration: unit.acceleration.to_i,
          armor_class: unit.armor_class.to_i,
          morale: unit.morale.to_i,
          siege_power: unit.siege_power.to_i,
          force_power: unit.force_power.to_i,
          command_bonus: unit.command_bonus.to_i,
          rank: unit.rank.to_i,
          faction_name: res.squad&.faction&.name.to_s,
          state: :alive,
          captor_id: nil,
          volleys_under_fire: 0,
          in_active_wave: false
        )
      end
    end

    list
  end

  def sanitize_directives(raw_directives, planet_results)
    results_by_squad = planet_results.group_by(&:squad_id)
    valid_squad_ids = results_by_squad.keys
    capturable_enemy_ids_by_squad = {}

    valid_squad_ids.each do |sq_id|
      capturable_enemy_ids_by_squad[sq_id] = planet_results.select do |r|
        r.squad_id != sq_id && CAPTURABLE_TYPES.include?(r.unit&.type)
      end.map(&:id)
    end

    sanitized = {}
    valid_squad_ids.each do |sq_id|
      sanitized[sq_id] = default_directive(sq_id)
    end

    Array(raw_directives).each do |entry|
      next unless entry.is_a?(Hash)

      sq_id = entry['squad_id'].to_i
      next unless valid_squad_ids.include?(sq_id)

      own_result_ids = results_by_squad[sq_id].map(&:id)
      valid_cap_ids = capturable_enemy_ids_by_squad[sq_id]

      entry_prio = Array(entry['entry_priority_result_ids']).map(&:to_i).select { |id| own_result_ids.include?(id) }.uniq
      protect_ids = Array(entry['protect_result_ids']).map(&:to_i).select { |id| own_result_ids.include?(id) }.uniq
      target_types = Array(entry['target_priority_types']).map(&:to_s).select { |t| ALL_COMBAT_TYPES.include?(t) }.uniq
      hold_types = Array(entry['hold_ordnance_for_types']).map(&:to_s).select { |t| ALL_COMBAT_TYPES.include?(t) }.uniq
      capture_target_ids = Array(entry['capture_target_result_ids']).map(&:to_i).select { |id| valid_cap_ids.include?(id) }.uniq

      post_space = VALID_POST_SPACE.include?(entry['post_space_action'].to_s) ? entry['post_space_action'].to_s : 'none'
      post_space = 'capture' if post_space == 'none' && capture_target_ids.any?

      raw_ion = VALID_ION_MODES.include?(entry['ion_mode'].to_s) ? entry['ion_mode'].to_s : 'destroy'
      ion_mode = %w[block capture].include?(post_space) ? 'disable' : raw_ion

      warrior_focus = VALID_WARRIOR_FOCUS.include?(entry['warrior_focus'].to_s) ? entry['warrior_focus'].to_s : 'all'
      retreat_policy = VALID_RETREAT_POLICIES.include?(entry['retreat_policy'].to_s) ? entry['retreat_policy'].to_s : 'standard'
      retreat_loss_pct = entry['retreat_loss_pct'].present? ? entry['retreat_loss_pct'].to_i.clamp(10, 95) : 50

      sanitized[sq_id] = {
        squad_id: sq_id,
        entry_priority_result_ids: entry_prio,
        target_priority_types: target_types,
        ion_mode: ion_mode,
        post_space_action: post_space,
        capture_target_result_ids: capture_target_ids,
        warrior_focus: warrior_focus,
        retreat_policy: retreat_policy,
        retreat_loss_pct: retreat_loss_pct,
        protect_result_ids: protect_ids,
        hold_ordnance_for_types: hold_types
      }
    end

    sanitized
  end

  def default_directive(squad_id)
    {
      squad_id: squad_id,
      entry_priority_result_ids: [],
      target_priority_types: [],
      ion_mode: 'destroy',
      post_space_action: 'none',
      capture_target_result_ids: [],
      warrior_focus: 'all',
      retreat_policy: 'standard',
      retreat_loss_pct: 50,
      protect_result_ids: [],
      hold_ordnance_for_types: []
    }
  end

  # ----------------------------------------------------------------------------
  # ESTÁGIO 0 — INFILTRAÇÃO E WARRIORS
  # ----------------------------------------------------------------------------

  def resolve_stage_0_warriors!(combatants, directives, distance_km)
    warriors = combatants.select { |c| c.type == 'Warrior' && c.active_combatant? }
    return if warriors.empty?

    wave_tracker = {}
    MAX_VOLLEYS.times do |volley_idx|
      volley_num = volley_idx + 1
      active_warriors = combatants.select { |c| c.type == 'Warrior' && c.active_combatant? }
      break if active_warriors.empty?

      refresh_waves!(active_warriors, directives, wave_tracker)
      wave_shooters = active_warriors.select(&:in_active_wave)
      break if wave_shooters.empty?

      any_valid_target = wave_shooters.any? do |w|
        stage_0_targets_for(w, combatants, directives[w.squad_id]).any?
      end
      break unless any_valid_target

      process_retreats!(wave_shooters, combatants, directives, volley_num, interdictor_present: false)
      wave_shooters = active_warriors.select { |c| c.active_combatant? && c.in_active_wave }
      break if wave_shooters.empty?

      execute_simultaneous_volley!(
        shooters: wave_shooters,
        all_combatants: combatants,
        directives: directives,
        volley_num: volley_num,
        distance_km: distance_km,
        stage: :stage_0
      )
    end
  end

  def stage_0_targets_for(warrior, combatants, directive)
    focus = directive[:warrior_focus]
    combatants.select do |t|
      next false unless t.alive? && t.squad_id != warrior.squad_id
      next false unless t.terrain == 'Ground'

      if t.type == 'Warrior'
        true
      elsif focus == 'embarked'
        !t.carrier_result_id.nil?
      elsif focus == 'ground'
        t.carrier_result_id.nil?
      else
        !t.carrier_result_id.nil?
      end
    end
  end

  # ----------------------------------------------------------------------------
  # ESTÁGIO 1 — ESPAÇO, BLOQUEIO DE FACILITY E CAPTURA COM INVASÃO
  # ----------------------------------------------------------------------------

  def resolve_stage_1_space!(combatants, directives, distance_km, ground_locked:)
    wave_tracker = {}

    MAX_VOLLEYS.times do |volley_idx|
      volley_num = volley_idx + 1
      space_units = combatants.select { |c| c.terrain == 'Space' && c.carrier_result_id.nil? && c.alive? }
      active_space = space_units.select(&:active_combatant?)

      # Continua até restar apenas 1 Squad vivo no espaço (exceto se a ordem for bloquear a Facility)
      break if active_space.map(&:squad_id).uniq.size <= 1
      break if facility_blockade_ready?(active_space, directives)

      refresh_waves!(active_space, directives, wave_tracker)
      wave_shooters = active_space.select(&:in_active_wave)
      break if wave_shooters.empty?

      any_target = wave_shooters.any? do |s|
        candidate_enemies_for(s, combatants, directives, :stage_1).any?
      end
      break unless any_target

      process_retreats_by_squad!(space_units, combatants, directives, volley_num, domain: :space)

      active_space = combatants.select { |c| c.terrain == 'Space' && c.carrier_result_id.nil? && c.active_combatant? }
      break if active_space.map(&:squad_id).uniq.size <= 1
      break if facility_blockade_ready?(active_space, directives)

      wave_shooters = active_space.select(&:in_active_wave)
      break if wave_shooters.empty?

      execute_simultaneous_volley!(
        shooters: wave_shooters,
        all_combatants: combatants,
        directives: directives,
        volley_num: volley_num,
        distance_km: distance_km,
        stage: :stage_1
      )
    end

    resolve_post_space_disembark_and_boarding!(combatants, directives, distance_km: distance_km, ground_locked: ground_locked)
  end

  # Única exceção para encerrar o combate espacial com mais de 1 Squad vivo:
  # o vencedor ordenou bloquear (`block`) e o inimigo possui apenas Facility(ies) restante(s).
  def facility_blockade_ready?(active_space, directives)
    squads_with_active = active_space.map(&:squad_id).uniq
    return false unless squads_with_active.size == 2

    squads_with_active.any? do |winner_sq|
      dir = directives[winner_sq] || default_directive(winner_sq)
      next false unless dir[:post_space_action] == 'block'

      my_mobile = active_space.select { |c| c.squad_id == winner_sq && c.mobile_space_ship? }
      next false if my_mobile.empty?

      enemy_active = active_space.reject { |c| c.squad_id == winner_sq }
      next false if enemy_active.empty?

      specific_ids = dir[:capture_target_result_ids]
      enemy_active.all? do |e|
        e.type == 'Facility' && (specific_ids.empty? || specific_ids.include?(e.result_id))
      end
    end
  end

  def resolve_warrior_infiltration_captures!(combatants, directives, distance_km)
    directives.each do |sq_id, dir|
      next unless dir[:post_space_action] == 'capture'

      infiltrators = combatants.select do |c|
        c.squad_id == sq_id && c.type == 'Warrior' && c.active_combatant?
      end
      next if infiltrators.empty?

      enemy_warriors_alive = combatants.any? do |c|
        c.squad_id != sq_id && c.type == 'Warrior' && c.active_combatant?
      end
      next if enemy_warriors_alive

      specific_ids = dir[:capture_target_result_ids]
      candidate_targets = combatants.select do |t|
        t.terrain == 'Space' && t.carrier_result_id.nil? && t.alive? &&
          t.squad_id != sq_id && t.capturable_or_blockable? &&
          (specific_ids.empty? || specific_ids.include?(t.result_id))
      end
      next if candidate_targets.empty?

      candidate_targets.each do |target|
        alive_infiltrators = infiltrators.select(&:active_combatant?)
        break if alive_infiltrators.empty?

        enemy_garrison = combatants.select { |c| c.carrier_result_id == target.result_id && c.alive? }
        invasion_won = if enemy_garrison.empty?
                         true
                       else
                         resolve_boarding_invasion!(
                           attackers: alive_infiltrators,
                           defenders: enemy_garrison,
                           directives: directives,
                           distance_km: distance_km
                         )
                       end

        if invasion_won
          target.state = :captured
          target.captor_id = sq_id
          target.blocked = true
        end
      end
    end
  end

  def resolve_post_space_disembark_and_boarding!(combatants, directives, distance_km:, ground_locked:)
    embarked_units = combatants.select { |c| !c.carrier_result_id.nil? && c.alive? }
    embarked_units.group_by(&:carrier_result_id).each do |carrier_res_id, passengers|
      carrier_units = combatants.select { |c| c.result_id == carrier_res_id }
      next if carrier_units.empty?

      if carrier_units.all? { |c| c.state == :blasted }
        ejected_count = (passengers.size * 0.50).floor
        passengers.each_with_index do |p, idx|
          if idx < ejected_count && !ground_locked
            p.carrier_result_id = nil
          else
            p.state = :blasted
          end
        end
      elsif carrier_units.any? { |c| c.state == :fled }
        passengers.each { |p| p.state = :fled }
      end
    end

    active_space = combatants.select { |c| c.terrain == 'Space' && c.carrier_result_id.nil? && c.active_combatant? }
    mobile_active = active_space.select(&:mobile_space_ship?)
    mobile_squads = mobile_active.map(&:squad_id).uniq
    return unless mobile_squads.size == 1

    winner_squad_id = mobile_squads.first
    winner_directive = directives[winner_squad_id] || default_directive(winner_squad_id)
    action = winner_directive[:post_space_action]
    specific_ids = winner_directive[:capture_target_result_ids]

    alive_capital_ships = mobile_active.select { |c| c.type == 'CapitalShip' }
    alive_carriers = mobile_active.select { |c| %w[CapitalShip LightTransport].include?(c.type) }
    winner_carrier_ids = alive_carriers.map(&:result_id).uniq

    embarked_winner_troops = combatants.select do |c|
      c.alive? && c.squad_id == winner_squad_id && winner_carrier_ids.include?(c.carrier_result_id)
    end

    disembarked_winner_warriors = combatants.select do |c|
      c.active_combatant? && c.squad_id == winner_squad_id && c.type == 'Warrior' && c.carrier_result_id.nil?
    end

    remaining_enemy_structures = combatants.select do |c|
      c.terrain == 'Space' && c.carrier_result_id.nil? && c.alive? &&
        c.squad_id != winner_squad_id && c.capturable_or_blockable?
    end

    if %w[block capture].include?(action) && remaining_enemy_structures.any?
      remaining_enemy_structures.each do |target|
        next if specific_ids.any? && !specific_ids.include?(target.result_id)

        if action == 'capture'
          attempt_boarding_capture!(
            target: target,
            winner_squad_id: winner_squad_id,
            embarked_winner_troops: embarked_winner_troops + disembarked_winner_warriors,
            alive_capital_ships: alive_capital_ships,
            combatants: combatants,
            directives: directives,
            distance_km: distance_km
          )
        elsif target.type == 'Facility' && (alive_capital_ships.any? || target.blocked)
          target.blocked = true
        end
      end
    end

    unless ground_locked
      embarked_winner_troops.select(&:alive?).each { |c| c.carrier_result_id = nil }
    end
  end

  def attempt_boarding_capture!(target:, winner_squad_id:, embarked_winner_troops:, alive_capital_ships:, combatants:, directives:, distance_km:)
    return unless target.capturable_or_blockable?

    boarding_pool = embarked_winner_troops.select { |c| c.active_combatant? && GROUND_TYPES.include?(c.type) }
    enemy_garrison = combatants.select { |c| c.carrier_result_id == target.result_id && c.alive? }

    if boarding_pool.empty?
      target.blocked = true if alive_capital_ships.any? || target.blocked
      return
    end

    invasion_won = if enemy_garrison.empty?
                     true
                   else
                     resolve_boarding_invasion!(
                       attackers: boarding_pool,
                       defenders: enemy_garrison,
                       directives: directives,
                       distance_km: distance_km
                     )
                   end

    if invasion_won
      target.state = :captured
      target.captor_id = winner_squad_id
      target.blocked = true
    else
      target.blocked = true if alive_capital_ships.any? || target.blocked
    end
  end

  def resolve_boarding_invasion!(attackers:, defenders:, directives:, distance_km:)
    all_boarding = attackers + defenders
    all_boarding.each { |c| c.in_active_wave = false }
    wave_tracker = {}

    MAX_VOLLEYS.times do |_volley_idx|
      active_atk = attackers.select(&:active_combatant?)
      active_def = defenders.select(&:active_combatant?)

      return true if active_def.empty? && active_atk.any?
      return false if active_atk.empty?

      active_both = active_atk + active_def
      refresh_waves!(active_both, directives, wave_tracker)
      wave_shooters = active_both.select(&:in_active_wave)
      break if wave_shooters.empty?

      cmd_bonus_by_squad = wave_shooters.group_by(&:squad_id).transform_values do |list|
        list.map(&:command_bonus).max.to_i > 0 ? 1.05 : 1.0
      end

      ordered_shooters = wave_shooters.sort_by { |s| [-(s.speed + s.acceleration), s.uid] }
      volley_attacks = ordered_shooters.filter_map do |shooter|
        enemies = active_both.select { |t| t.alive? && t.squad_id != shooter.squad_id }
        next if enemies.empty?

        {
          shooter: shooter,
          enemies: enemies,
          cmd_mult: cmd_bonus_by_squad[shooter.squad_id] || 1.0
        }
      end

      volley_attacks.each do |atk|
        shooter = atk[:shooter]
        directive = directives[shooter.squad_id] || default_directive(shooter.squad_id)
        alive_enemies = atk[:enemies].select(&:alive?)
        next if alive_enemies.empty?

        ordered_targets = sort_targets_for_shooter(
          shooter: shooter,
          enemies: alive_enemies,
          directive: directive,
          use_ordnance: false,
          directives: directives
        )

        apply_shooter_damage_to_targets!(
          shooter: shooter,
          targets: ordered_targets,
          use_ordnance: false,
          cmd_mult: atk[:cmd_mult],
          directive: directive,
          distance_km: [distance_km, 3].min
        )
      end
    end

    attackers.any?(&:active_combatant?) && defenders.none?(&:active_combatant?)
  end

  # ----------------------------------------------------------------------------
  # ESTÁGIO 2 — SOLO (GROUND)
  # ----------------------------------------------------------------------------

  def resolve_stage_2_ground!(combatants, directives, distance_km)
    wave_tracker = {}

    MAX_VOLLEYS.times do |volley_idx|
      volley_num = volley_idx + 1
      ground_units = combatants.select { |c| c.terrain == 'Ground' && c.carrier_result_id.nil? && c.alive? }
      active_ground = ground_units.select(&:active_combatant?)

      break if active_ground.map(&:squad_id).uniq.size <= 1

      refresh_waves!(active_ground, directives, wave_tracker)
      wave_shooters = active_ground.select(&:in_active_wave)
      break if wave_shooters.empty?

      process_retreats_by_squad!(ground_units, combatants, directives, volley_num, domain: :ground)

      active_ground = combatants.select { |c| c.terrain == 'Ground' && c.carrier_result_id.nil? && c.active_combatant? }
      break if active_ground.map(&:squad_id).uniq.size <= 1

      wave_shooters = active_ground.select(&:in_active_wave)
      break if wave_shooters.empty?

      execute_simultaneous_volley!(
        shooters: wave_shooters,
        all_combatants: combatants,
        directives: directives,
        volley_num: volley_num,
        distance_km: distance_km,
        stage: :stage_2
      )
    end
  end

  # ----------------------------------------------------------------------------
  # GESTÃO DE ONDAS POR (SQUAD, UNIT) E REFORÇOS (70% DE ATRITO)
  # ----------------------------------------------------------------------------

  def refresh_waves!(active_units, directives, wave_tracker)
    active_units.group_by { |c| [c.squad_id, c.unit_id] }.each do |key, pool|
      sq_id = key[0]
      cap = pool.first.wave_cap
      tracker = wave_tracker[key] ||= { initial_wave_size: 0 }

      current_in_wave = pool.select(&:in_active_wave)
      if current_in_wave.empty?
        ordered = order_pool_for_entry(pool, directives[sq_id])
        selected = ordered.first(cap)
        selected.each { |c| c.in_active_wave = true }
        tracker[:initial_wave_size] = selected.size
      else
        losses = tracker[:initial_wave_size] - current_in_wave.size
        threshold = (tracker[:initial_wave_size] * REINFORCE_RATIO).ceil
        if losses >= [threshold, 1].max && current_in_wave.size < cap
          reserves = order_pool_for_entry(pool.reject(&:in_active_wave), directives[sq_id])
          needed = cap - current_in_wave.size
          reinforcements = reserves.first(needed)
          reinforcements.each { |c| c.in_active_wave = true }
          tracker[:initial_wave_size] = current_in_wave.size + reinforcements.size
        end
      end
    end
  end

  def order_pool_for_entry(pool, directive)
    prio_ids = directive ? directive[:entry_priority_result_ids] : []
    pool.sort_by do |c|
      idx = prio_ids.index(c.result_id)
      prio_rank = idx.nil? ? 999 : idx
      armed_rank = c.ordnance_attack > 0 ? 0 : 1
      [prio_rank, armed_rank, c.result_id, c.uid]
    end
  end

  # ----------------------------------------------------------------------------
  # RECUO / FUGA E INTERDICTOR
  # ----------------------------------------------------------------------------

  def process_retreats_by_squad!(domain_units, all_combatants, directives, volley_num, domain:)
    interdictor_present = (domain == :space) && all_combatants.any? do |c|
      c.terrain == 'Space' && c.acronym == 'INT' && c.active_combatant?
    end

    domain_units.group_by(&:squad_id).each do |sq_id, squad_units|
      active_squad_units = squad_units.select(&:active_combatant?)
      next if active_squad_units.empty?

      enemy_int = interdictor_present && all_combatants.any? do |c|
        c.terrain == 'Space' && c.acronym == 'INT' && c.active_combatant? && c.squad_id != sq_id
      end
      next if enemy_int

      directive = directives[sq_id] || default_directive(sq_id)
      policy = directive[:retreat_policy]
      next if policy == 'fight_to_death'

      all_squad_domain = all_combatants.select { |c| c.squad_id == sq_id && c.terrain == (domain == :space ? 'Space' : 'Ground') }
      initial_count = all_squad_domain.size
      lost_count = all_squad_domain.count { |c| %i[blasted captured].include?(c.state) || c.blocked }
      loss_ratio = initial_count > 0 ? (lost_count.to_f / initial_count) : 0.0

      avg_morale = active_squad_units.sum(&:morale).to_f / active_squad_units.size
      max_cmd = active_squad_units.map(&:command_bonus).max.to_i
      morale_threshold = (0.50 + ((avg_morale + max_cmd - 50) * 0.005)).clamp(0.40, 0.85)

      should_retreat = case policy
                       when 'immediate'
                         volley_num >= 1
                       when 'on_loss_threshold'
                         loss_ratio >= (directive[:retreat_loss_pct] / 100.0)
                       else
                         loss_ratio >= morale_threshold
                       end

      next unless should_retreat

      active_squad_units.select(&:can_flee).each do |unit|
        required_volleys = policy == 'immediate' ? 0 : (unit.speed >= 80 ? 2 : 3)
        if unit.volleys_under_fire >= required_volleys
          unit.state = :fled
          unit.in_active_wave = false
        end
      end
    end
  end

  def process_retreats!(wave_shooters, _all_combatants, directives, _volley_num, interdictor_present:)
    return if interdictor_present

    wave_shooters.each do |unit|
      next unless unit.can_flee && unit.active_combatant?

      directive = directives[unit.squad_id] || default_directive(unit.squad_id)
      next unless directive[:retreat_policy] == 'immediate'

      unit.state = :fled
      unit.in_active_wave = false
    end
  end

  # ----------------------------------------------------------------------------
  # EXECUÇÃO DE VOLEIO SIMULTÂNEO E GRUPOS FOCAIS DE ALVO
  # ----------------------------------------------------------------------------

  def execute_simultaneous_volley!(shooters:, all_combatants:, directives:, volley_num:, distance_km:, stage:)
    cmd_bonus_by_squad = shooters.group_by(&:squad_id).transform_values do |list|
      list.map(&:command_bonus).max.to_i > 0 ? 1.05 : 1.0
    end

    ordered_shooters = shooters.sort_by { |s| [-(s.speed + s.acceleration), s.uid] }
    volley_attacks = []

    ordered_shooters.each do |shooter|
      enemies = candidate_enemies_for(shooter, all_combatants, directives, stage)
      next if enemies.empty?

      directive = directives[shooter.squad_id] || default_directive(shooter.squad_id)
      primary_enemy_squad = choose_enemy_squad(enemies)
      squad_enemies = enemies.select { |e| e.squad_id == primary_enemy_squad }

      use_ordnance = false
      if shooter.ordnance_charges > 0 && shooter.ordnance_attack > 0
        hold_types = directive[:hold_ordnance_for_types]
        if hold_types.empty?
          use_ordnance = (volley_num == 1)
        else
          use_ordnance = squad_enemies.any? { |e| hold_types.include?(e.type) }
        end
      end

      volley_attacks << {
        shooter: shooter,
        enemy_squad_id: primary_enemy_squad,
        use_ordnance: use_ordnance,
        cmd_mult: cmd_bonus_by_squad[shooter.squad_id] || 1.0
      }

      shooter.ordnance_charges -= 1 if use_ordnance
    end

    volley_attacks.each do |atk|
      shooter = atk[:shooter]
      directive = directives[shooter.squad_id] || default_directive(shooter.squad_id)
      enemies = candidate_enemies_for(shooter, all_combatants, directives, stage)
                .select { |e| e.squad_id == atk[:enemy_squad_id] }
      next if enemies.empty?

      ordered_targets = sort_targets_for_shooter(
        shooter: shooter,
        enemies: enemies,
        directive: directive,
        use_ordnance: atk[:use_ordnance],
        directives: directives
      )

      apply_shooter_damage_to_targets!(
        shooter: shooter,
        targets: ordered_targets,
        use_ordnance: atk[:use_ordnance],
        cmd_mult: atk[:cmd_mult],
        directive: directive,
        distance_km: distance_km
      )
    end
  end

  def candidate_enemies_for(shooter, all_combatants, directives, stage)
    case stage
    when :stage_0
      stage_0_targets_for(shooter, all_combatants, directives[shooter.squad_id] || default_directive(shooter.squad_id))
    when :stage_1
      directive = directives[shooter.squad_id] || default_directive(shooter.squad_id)
      action = directive[:post_space_action]
      specific_ids = directive[:capture_target_result_ids]

      all_combatants.select do |t|
        next false unless t.terrain == 'Space' && t.carrier_result_id.nil? && t.alive? && t.squad_id != shooter.squad_id
        next false if action == 'block' && t.type == 'Facility' && t.blocked

        if action == 'capture' && specific_ids.any? && specific_ids.include?(t.result_id)
          other_active = all_combatants.any? do |o|
            o.terrain == 'Space' && o.carrier_result_id.nil? && o.active_combatant? &&
              o.squad_id == t.squad_id && !specific_ids.include?(o.result_id)
          end
          next false if other_active
        end

        true
      end
    when :stage_2
      all_combatants.select do |t|
        t.terrain == 'Ground' && t.carrier_result_id.nil? && t.alive? && t.squad_id != shooter.squad_id
      end
    else
      []
    end
  end

  def choose_enemy_squad(enemies)
    enemies.group_by(&:squad_id).max_by do |_sq_id, list|
      list.sum { |e| e.active_combatant? ? (e.laser_attack + e.ion_attack + e.ordnance_attack + 1) : 0 }
    end.first
  end

  def sort_targets_for_shooter(shooter:, enemies:, directive:, use_ordnance:, directives:)
    custom_order = directive[:target_priority_types]
    focal_groups = build_focal_groups_for(shooter: shooter, custom_order: custom_order, use_ordnance: use_ordnance)

    enemy_sq = enemies.first.squad_id
    enemy_dir = directives[enemy_sq] || default_directive(enemy_sq)
    protected_ids = enemy_dir[:protect_result_ids]
    has_active_escorts = protected_ids.any? && enemies.any? { |e| %w[Interceptor Fighter].include?(e.type) && e.active_combatant? }

    chosen_type_by_band = {}
    focal_groups.each_with_index do |band_types, band_idx|
      present_types = band_types.select { |t| enemies.any? { |e| e.type == t } }
      chosen_type_by_band[band_idx] = present_types.sample if present_types.size > 1
    end

    enemies.sort_by do |t|
      band_idx = focal_groups.index { |band| band.include?(t.type) } || 99
      within_band_rank = if chosen_type_by_band[band_idx]
                           (t.type == chosen_type_by_band[band_idx]) ? 0 : 1
                         else
                           band_types = focal_groups[band_idx] || []
                           band_types.index(t.type) || 99
                         end

      escort_penalty = (has_active_escorts && protected_ids.include?(t.result_id)) ? 2 : 0
      active_rank = t.active_combatant? ? 0 : 1
      damage_rank = t.hp_total

      [band_idx + escort_penalty, within_band_rank, active_rank, damage_rank, t.result_id, t.uid]
    end
  end

  def build_focal_groups_for(shooter:, custom_order:, use_ordnance:)
    default_groups = TARGET_FOCAL_GROUPS[shooter.type] || [ALL_COMBAT_TYPES]

    if custom_order.any?
      custom_bands = custom_order.map { |t| [t] }
      remaining_groups = default_groups.map { |band| band - custom_order }.reject(&:empty?)
      custom_bands + remaining_groups
    elsif use_ordnance && %w[Fighter LightTransport].include?(shooter.type)
      cap_band = [%w[CapitalShip Facility]]
      remaining_groups = default_groups.map { |band| band - %w[CapitalShip Facility] }.reject(&:empty?)
      cap_band + remaining_groups
    else
      default_groups
    end
  end

  # ----------------------------------------------------------------------------
  # CÁLCULO DE DANO, DISTÂNCIA, ÍONS (BLOQUEIO AO ZERAR SHIELD) E RESISTÊNCIA
  # ----------------------------------------------------------------------------

  def apply_shooter_damage_to_targets!(shooter:, targets:, use_ordnance:, cmd_mult:, directive:, distance_km:)
    vet_mult = 1.0 + ([shooter.level - 1, 0].max * 0.03).clamp(0.0, 0.30)
    dist_mods = distance_modifiers_for(shooter: shooter, distance_km: distance_km)
    ion_mode = directive[:ion_mode]

    raw_laser = shooter.laser_attack * LASER_BASE_MULT * rand(0.95..1.05) * vet_mult * cmd_mult * dist_mods[:laser]
    raw_ion   = shooter.ion_attack * ION_BASE_MULT * rand(0.95..1.05) * vet_mult * cmd_mult
    raw_ord   = use_ordnance ? (shooter.ordnance_attack * ORDNANCE_BASE_MULT * rand(0.95..1.05) * vet_mult * cmd_mult * dist_mods[:ordnance]) : 0.0

    rem_laser = raw_laser
    rem_ion   = raw_ion
    rem_ord   = raw_ord

    targets.each do |target|
      break if rem_laser <= 0.1 && rem_ion <= 0.1 && rem_ord <= 0.1
      next unless target.alive?

      target.volleys_under_fire += 1
      preserve_for_capture = should_preserve_target_hull?(target, directive)

      evasion = compute_evasion(shooter: shooter, target: target, is_ordnance: false, distance_km: distance_km)
      ord_evasion = compute_evasion(shooter: shooter, target: target, is_ordnance: true, distance_km: distance_km)

      if rem_ord > 0.1
        eff_ord = [rem_ord * (1.0 - ord_evasion), 0.0].max
        apply_hull_shield_damage!(target: target, damage: eff_ord, preserve_hull: preserve_for_capture)
        rem_ord = 0.0
      end

      if rem_ion > 0.1 && target.alive?
        eff_ion = [rem_ion * (1.0 - evasion), 0.0].max
        rem_ion = 0.0

        if target.shield > 0
          absorbed = [target.shield.to_f, eff_ion].min
          target.shield = [target.shield - absorbed.round, 0].max
          leftover_ion = eff_ion - absorbed

          if target.shield <= 0
            if ion_mode == 'disable' && target.capturable_or_blockable? && target.hull > 0
              target.blocked = true
              target.in_active_wave = false
            elsif leftover_ion > 0
              apply_hull_shield_damage!(target: target, damage: leftover_ion * 0.50, preserve_hull: preserve_for_capture)
            end
          end
        elsif ion_mode == 'disable' && target.capturable_or_blockable? && target.hull > 0
          target.blocked = true
          target.in_active_wave = false
        else
          apply_hull_shield_damage!(target: target, damage: eff_ion * 0.50, preserve_hull: preserve_for_capture)
        end
      end

      if rem_laser > 0.1 && target.alive?
        next if ion_mode == 'disable' && target.blocked

        laser_mult = 1.0

        if ANTI_CAPITAL_TYPES.include?(target.type) && !ANTI_CAPITAL_TYPES.include?(shooter.type)
          laser_mult *= 0.25
        end

        if shooter.type == 'Warrior' && target.type == 'Warrior' && shooter.force_power > target.force_power
          force_diff = shooter.force_power - target.force_power
          laser_mult += (force_diff * 0.0025).clamp(0.0, 0.25)
        end

        siege_bonus = 0.0
        if target.terrain == 'Ground' && shooter.siege_power > 0 && target.armor_class >= 2
          siege_bonus = shooter.siege_power * 1.5
        end

        net_laser = [rem_laser * laser_mult * (1.0 - evasion) + siege_bonus, 0.0].max
        hp_before = effective_hp_with_armor(target)
        apply_hull_shield_damage!(target: target, damage: net_laser, preserve_hull: preserve_for_capture)

        if !target.alive? && net_laser > hp_before
          excess_ratio = (net_laser - hp_before) / [net_laser, 1.0].max
          rem_laser *= excess_ratio
        else
          rem_laser = 0.0
        end
      end
    end
  end

  def effective_hp_with_armor(target)
    armor_factor = 1.0 + ([target.armor_class, 0].max * 0.03)
    target.shield.to_f + (target.hull.to_f * armor_factor)
  end

  def should_preserve_target_hull?(target, directive)
    return false unless target.capturable_or_blockable?
    return false unless %w[block capture].include?(directive[:post_space_action])

    specific_ids = directive[:capture_target_result_ids]
    specific_ids.empty? || specific_ids.include?(target.result_id)
  end

  def distance_modifiers_for(shooter:, distance_km:)
    if distance_km <= 4
      laser_mod = %w[Fighter Interceptor LightTransport Warrior Infantry].include?(shooter.type) ? 1.15 : 1.0
      { laser: laser_mod, ordnance: 0.85 }
    elsif distance_km >= 6
      laser_mod = if %w[CapitalShip Facility Artillery].include?(shooter.type)
                    1.15
                  elsif %w[Fighter Interceptor LightTransport Infantry].include?(shooter.type)
                    0.85
                  else
                    1.0
                  end
      { laser: laser_mod, ordnance: 1.20 }
    else
      { laser: 1.0, ordnance: 1.0 }
    end
  end

  def compute_evasion(shooter:, target:, is_ordnance:, distance_km:)
    base = target.maneuverability >= 90 ? 0.18 : 0.10
    speed_delta = ((target.speed - shooter.speed) * 0.0005).clamp(-0.05, 0.05)
    accel_bonus = (distance_km <= 4 && target.acceleration >= 16) ? 0.03 : 0.0
    vet_bonus = ([target.level - 1, 0].max * 0.01).clamp(0.0, 0.05)
    ct_bonus = (is_ordnance && target.has_countermeasure) ? 0.15 : 0.0

    force_deflect = if target.type == 'Warrior' && target.force_power >= 50 && shooter.faction_name != 'Mandalorians'
                      0.15
                    else
                      0.0
                    end

    (base + speed_delta + accel_bonus + vet_bonus + ct_bonus + force_deflect).clamp(0.0, 0.35)
  end

  def apply_hull_shield_damage!(target:, damage:, preserve_hull: false)
    return if damage <= 0 || !target.alive?

    remaining = damage
    if target.shield > 0
      absorbed = [target.shield.to_f, remaining].min
      target.shield = [target.shield - absorbed.round, 0].max
      remaining -= absorbed
    end

    if remaining > 0
      armor_mitigation = 100.0 / (100.0 + [target.armor_class, 0].max * 3.0)
      hull_damage = remaining * armor_mitigation
      min_hull = preserve_hull ? 1 : 0
      target.hull = [target.hull - hull_damage.round, min_hull].max
    end

    if target.hull <= 0
      target.hull = 0
      target.shield = 0
      target.in_active_wave = false
      target.state = :blasted
    end
  end

  # ----------------------------------------------------------------------------
  # CONSOLIDAÇÃO FINAL NO RESULT (blasted, fled, captured, captor_id, blocked)
  # ----------------------------------------------------------------------------

  def consolidate_results!(planet_results, combatants, manual_flags)
    by_result_id = combatants.group_by(&:result_id)

    planet_results.each do |res|
      terrain = normalized_terrain(res.unit)
      next if terrain == 'Space' && manual_flags[:space]
      next if terrain == 'Ground' && manual_flags[:ground]

      units = by_result_id[res.id] || []
      qty = res.quantity.to_i
      non_groupable = !res.unit&.groupable?
      capturable_type = CAPTURABLE_TYPES.include?(res.unit&.type)
      in_prod = res.in_production?
      can_move = res.movable? && !in_prod

      blasted = units.count { |u| u.state == :blasted }.clamp(0, qty)
      fled    = can_move ? units.count { |u| u.state == :fled }.clamp(0, qty - blasted) : 0

      captured = if capturable_type
                   units.count { |u| u.state == :captured }.clamp(0, qty - blasted - fled)
                 else
                   0
                 end

      captor_id = nil
      if captured > 0
        captor_id = units.find { |u| u.state == :captured }&.captor_id
        if captor_id.nil? || captor_id == res.squad_id
          captured = 0
          captor_id = nil
        end
      end

      is_blocked = if capturable_type
                     unit = units.first
                     captured > 0 ? true : (unit&.blocked || false)
                   else
                     false
                   end

      attrs = {
        blasted: blasted,
        fled: fled,
        captured: captured,
        captor_id: captor_id,
        blocked: is_blocked
      }

      if non_groupable
        unit = units.first
        if blasted >= qty && qty > 0
          attrs[:shield] = 0
          attrs[:hull]   = 0
        else
          attrs[:shield] = unit ? unit.shield.clamp(0, unit.max_shield) : res.shield.to_i
          attrs[:hull]   = unit ? unit.hull.clamp(0, unit.max_hull) : res.hull.to_i
        end
      end

      res.allow_ai_resolution = true
      if res.update(attrs)
        Rails.logger.info("[CombatEngine] Result ##{res.id} (#{res.unit&.name}): #{attrs.inspect}")
      else
        Rails.logger.warn("[CombatEngine] Fallback update_columns Result ##{res.id}: #{res.errors.full_messages.join(', ')}")
        res.update_columns(attrs)
      end
    end
  end

  def compute_manual_domains(planet_results)
    domains = Hash.new { |h, k| h[k] = { space: false, ground: false } }

    planet_results.each do |res|
      next unless manual_result_filled?(res)

      terrain = normalized_terrain(res.unit)
      domains[res.planet_id][:space]  = true if terrain == 'Space'
      domains[res.planet_id][:ground] = true if terrain == 'Ground'
    end

    domains
  end

  def manual_result_filled?(result)
    result.blasted.to_i > 0 || result.fled.to_i > 0 || result.captured.to_i > 0 || result.captor_id.present?
  end

  def normalized_terrain(unit)
    t = unit&.terrain.to_s.strip
    return 'Space' if t.casecmp('Space').zero?
    return 'Ground' if t.casecmp('Ground').zero?
    return 'Ground' if %w[Warrior Infantry Artillery].include?(unit&.type)

    'Space'
  end

  def parse_distance_km(description)
    match = description.to_s.match(/(\d+)\s*km/i)
    match ? match[1].to_i.clamp(3, 7) : 5
  end
end