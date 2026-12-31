# frozen_string_literal: true

# ==============================================================================
# MOTOR DE COMBATE TÁTICO EM MEMÓRIA — XWSG
# ==============================================================================
class CombatEngine
  SPACE_TYPES        = %w[Facility CapitalShip LightTransport Interceptor Fighter Bomber].freeze
  MOBILE_SPACE_TYPES = %w[CapitalShip LightTransport Interceptor Fighter Bomber].freeze
  GROUND_TYPES       = %w[Warrior Infantry Artillery Outpost].freeze
  ALL_COMBAT_TYPES   = (SPACE_TYPES + GROUND_TYPES).uniq.freeze

  ANTI_CAPITAL_TYPES = %w[Bomber CapitalShip Facility].freeze
  CAPTURABLE_TYPES   = %w[Facility CapitalShip Outpost].freeze

  MAX_VOLLEYS        = 500

  LASER_BASE_MULT    = 5.0
  ION_BASE_MULT      = 6.5
  ORDNANCE_BASE_MULT = 12.0

  ORDNANCE_CLEAVE_RATIO       = 0.12
  ORDNANCE_CLEAVE_MAX_TARGETS = 2
  SIEGE_CLEAVE_RATIO          = 0.15
  SIEGE_CLEAVE_MAX_TARGETS    = 2

  VALID_ION_MODES        = %w[destroy disable].freeze
  VALID_POST_SPACE       = %w[none block capture].freeze
  VALID_WARRIOR_FOCUS    = %w[all embarked ground].freeze
  VALID_RETREAT_POLICIES = %w[standard immediate on_loss_threshold fight_to_death].freeze
  VALID_FIRE_MODES       = %w[auto spread focus].freeze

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
      %w[Artillery Infantry],
      %w[Outpost]
    ],
    'Infantry' => [
      %w[Infantry Artillery],
      %w[Warrior],
      %w[Outpost]
    ],
    'Artillery' => [
      %w[Outpost],
      %w[Infantry Artillery],
      %w[Warrior]
    ],
    'Outpost' => [
      %w[Infantry],
      %w[Warrior Artillery],
      %w[Outpost]
    ]
  }.freeze

  Combatant = Struct.new(
    :uid, :result_id, :squad_id, :unit_id, :unit_name, :acronym, :type, :terrain,
    :groupable, :can_flee, :blocked, :in_production, :carrier_result_id,
    :shield, :max_shield, :hull, :max_hull, :level,
    :laser_attack, :ion_attack, :ordnance_attack, :has_countermeasure,
    :ordnance_charges, :maneuverability, :speed, :acceleration,
    :armor_class, :morale, :siege_power, :force_power, :command_bonus, :rank,
    :faction_name, :state, :captor_id, :volleys_under_fire, :used_special_action,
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

    unless manual_flags[:space]
      # Warriors podem abordar diretamente apenas 1 alvo espacial ANTES do combate espacial e dos combates terrestres/embarcados
      resolve_warrior_infiltration_captures!(combatants, directives, distance_km) unless manual_flags[:ground]
      resolve_stage_1_space!(combatants, directives, distance_km, ground_locked: manual_flags[:ground])
    end

    unless manual_flags[:ground]
      resolve_stage_2_ground!(combatants, directives, distance_km)
    end

    consolidate_results!(planet_results, combatants, manual_flags, directives)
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

      # Unidades blocked/captured no turno anterior recuperam os sistemas ao entrar no combate
      initial_blocked = false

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
          used_special_action: false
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
      valid_enemy_ids = planet_results.reject { |r| r.squad_id == sq_id }.map(&:id)
      valid_enemy_squad_ids = valid_squad_ids - [sq_id]
      valid_cap_ids = capturable_enemy_ids_by_squad[sq_id]

      entry_prio = Array(entry['entry_priority_result_ids']).map(&:to_i).select { |id| own_result_ids.include?(id) }.uniq
      protect_ids = Array(entry['protect_result_ids']).map(&:to_i).select { |id| own_result_ids.include?(id) }.uniq
      target_types = Array(entry['target_priority_types']).map(&:to_s).select { |t| ALL_COMBAT_TYPES.include?(t) }.uniq
      hold_types = Array(entry['hold_ordnance_for_types']).map(&:to_s).select { |t| ALL_COMBAT_TYPES.include?(t) }.uniq
      capture_target_ids = Array(entry['capture_target_result_ids']).map(&:to_i).select { |id| valid_cap_ids.include?(id) }.uniq
      ignored_squad_ids = Array(entry['ignored_squad_ids']).map(&:to_i).select { |id| valid_enemy_squad_ids.include?(id) }.uniq

      excluded_targets = Array(entry['excluded_targets']).filter_map do |pair|
        next unless pair.is_a?(Hash)

        atk_id = pair['attacker_result_id'].to_i
        tgt_id = pair['target_result_id'].to_i
        next unless own_result_ids.include?(atk_id) && valid_enemy_ids.include?(tgt_id)

        { attacker_result_id: atk_id, target_result_id: tgt_id }
      end.uniq

      post_space = VALID_POST_SPACE.include?(entry['post_space_action'].to_s) ? entry['post_space_action'].to_s : 'none'
      post_space = 'capture' if post_space == 'none' && capture_target_ids.any?

      raw_ion = VALID_ION_MODES.include?(entry['ion_mode'].to_s) ? entry['ion_mode'].to_s : 'destroy'
      ion_mode = %w[block capture].include?(post_space) ? 'disable' : raw_ion

      warrior_focus = VALID_WARRIOR_FOCUS.include?(entry['warrior_focus'].to_s) ? entry['warrior_focus'].to_s : 'all'
      retreat_policy = VALID_RETREAT_POLICIES.include?(entry['retreat_policy'].to_s) ? entry['retreat_policy'].to_s : 'fight_to_death'
      retreat_loss_pct = entry['retreat_loss_pct'].present? ? entry['retreat_loss_pct'].to_i.clamp(10, 95) : 50
      raw_dest_id = entry['retreat_destination_planet_id'].to_i
      retreat_dest_id = raw_dest_id > 0 && Planet.exists?(id: raw_dest_id) ? raw_dest_id : nil
      fire_mode = VALID_FIRE_MODES.include?(entry['fire_mode'].to_s) ? entry['fire_mode'].to_s : 'auto'

      sanitized[sq_id] = {
        squad_id: sq_id,
        entry_priority_result_ids: entry_prio,
        target_priority_types: target_types,
        ion_mode: ion_mode,
        post_space_action: post_space,
        capture_target_result_ids: capture_target_ids,
        ignored_squad_ids: ignored_squad_ids,
        excluded_targets: excluded_targets,
        warrior_focus: warrior_focus,
        retreat_policy: retreat_policy,
        retreat_loss_pct: retreat_loss_pct,
        retreat_destination_planet_id: retreat_dest_id,
        protect_result_ids: protect_ids,
        hold_ordnance_for_types: hold_types,
        fire_mode: fire_mode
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
      ignored_squad_ids: [],
      excluded_targets: [],
      warrior_focus: 'all',
      retreat_policy: 'fight_to_death',
      retreat_loss_pct: 50,
      retreat_destination_planet_id: nil,
      protect_result_ids: [],
      hold_ordnance_for_types: [],
      fire_mode: 'auto'
    }
  end

  # ----------------------------------------------------------------------------
  # ESTÁGIO 1 — ESPAÇO (100% DAS UNIDADES ATIVAS, SEM ONDAS)
  # ----------------------------------------------------------------------------

  def resolve_stage_1_space!(combatants, directives, distance_km, ground_locked:)
    MAX_VOLLEYS.times do |volley_idx|
      volley_num = volley_idx + 1
      space_units = combatants.select { |c| c.terrain == 'Space' && c.carrier_result_id.nil? && c.alive? }
      active_space = space_units.select(&:active_combatant?)

      break if active_space.empty?
      break if facility_blockade_ready?(active_space, directives)

      any_target = active_space.any? do |s|
        candidate_enemies_for(s, combatants, directives, :stage_1).any?
      end
      break unless any_target

      process_retreats_by_squad!(space_units, combatants, directives, volley_num, domain: :space)

      active_space = combatants.select { |c| c.terrain == 'Space' && c.carrier_result_id.nil? && c.alive? && c.active_combatant? }
      break if active_space.empty?
      break if facility_blockade_ready?(active_space, directives)

      execute_simultaneous_volley!(
        shooters: active_space,
        all_combatants: combatants,
        directives: directives,
        volley_num: volley_num,
        distance_km: distance_km,
        stage: :stage_1
      )
    end

    resolve_post_space_disembark_and_boarding!(combatants, directives, distance_km: distance_km, ground_locked: ground_locked)
  end

  # Só encerra antecipadamente para bloqueio quando todas as defesas espaciais inimigas
  # (além de Facilities) foram derrotadas e há uma CapitalShip ativa ordenada a bloquear.
  def facility_blockade_ready?(active_space, directives)
    squads_with_active = active_space.map(&:squad_id).uniq
    return false unless squads_with_active.size == 2

    squads_with_active.any? do |winner_sq|
      dir = directives[winner_sq] || default_directive(winner_sq)
      next false unless dir[:post_space_action] == 'block'

      my_capital_ships = active_space.select { |c| c.squad_id == winner_sq && c.type == 'CapitalShip' }
      next false if my_capital_ships.empty?

      enemy_active = active_space.reject { |c| c.squad_id == winner_sq }
      next false if enemy_active.empty?

      enemy_only_facilities = enemy_active.all? { |e| e.type == 'Facility' }
      next false unless enemy_only_facilities

      specific_ids = dir[:capture_target_result_ids]
      enemy_active.all? { |e| specific_ids.empty? || specific_ids.include?(e.result_id) }
    end
  end

  # Warriors livres podem abordar diretamente APENAS 1 alvo espacial (CapitalShip ou Facility)
  # antes do combate espacial e dos combates terrestres/embarcados.
  # Para bloquear OU capturar, o Warrior precisa vencer toda a guarnição inimiga designada.
  def resolve_warrior_infiltration_captures!(combatants, directives, distance_km)
    directives.each do |sq_id, dir|
      next unless %w[capture block].include?(dir[:post_space_action])

      ignored_squads = dir[:ignored_squad_ids] || []
      excluded       = dir[:excluded_targets] || []

      available_warriors = combatants.select do |c|
        c.squad_id == sq_id &&
          c.type == 'Warrior' &&
          c.carrier_result_id.nil? &&
          c.active_combatant? &&
          !c.used_special_action
      end
      next if available_warriors.empty?

      specific_ids = dir[:capture_target_result_ids]
      candidate_targets = combatants.select do |t|
        t.terrain == 'Space' && t.carrier_result_id.nil? && t.alive? &&
          t.squad_id != sq_id && t.capturable_or_blockable? &&
          !ignored_squads.include?(t.squad_id) &&
          (specific_ids.empty? || specific_ids.include?(t.result_id))
      end
      next if candidate_targets.empty?

      candidate_targets.each do |target|
        warrior = available_warriors.find do |w|
          w.active_combatant? &&
            !w.used_special_action &&
            excluded.none? { |ex| ex[:attacker_result_id] == w.result_id && ex[:target_result_id] == target.result_id }
        end
        next unless warrior

        enemy_garrison = combatants.select { |c| c.carrier_result_id == target.result_id && c.alive? }
        invasion_won = if enemy_garrison.empty?
                         true
                       else
                         resolve_boarding_invasion!(
                           attackers: [warrior],
                           defenders: enemy_garrison,
                           directives: directives,
                           distance_km: distance_km
                         )
                       end

        warrior.used_special_action = true

        if invasion_won
          if dir[:post_space_action] == 'block'
            target.blocked = true
          else
            target.state = :captured
            target.captor_id = sq_id
            target.blocked = true
          end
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
        warriors, others = passengers.partition { |p| p.type == 'Warrior' }

        # Warriors embarcados SEMPRE desembarcam se o transporte for destruído antes de sua atuação
        unless ground_locked
          warriors.each { |w| w.carrier_result_id = nil }
        end

        # Demais unidades embarcadas: escape pods de 50% arredondando para cima (.ceil)
        ejected_count = (others.size * 0.50).ceil
        others.each_with_index do |p, idx|
          if idx < ejected_count && !ground_locked
            p.carrier_result_id = nil
          else
            p.state = :blasted
          end
        end
      elsif carrier_units.any? { |c| c.state == :fled }
        fled_carriers = carrier_units.count { |c| c.state == :fled }
        total_carriers = [carrier_units.size, 1].max
        flee_ratio = fled_carriers.to_f / total_carriers
        fleeing_passenger_count = (passengers.size * flee_ratio).ceil.clamp(0, passengers.size)

        passengers.each_with_index do |p, idx|
          if p.terrain == 'Space'
            p.carrier_result_id = nil unless ground_locked
          elsif idx < fleeing_passenger_count
            p.state = :fled
          end
        end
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
    ignored_squads = winner_directive[:ignored_squad_ids] || []

    alive_capital_ships = mobile_active.select { |c| c.type == 'CapitalShip' }
    alive_carriers = mobile_active.select { |c| %w[CapitalShip LightTransport].include?(c.type) }
    winner_carrier_ids = alive_carriers.map(&:result_id).uniq

    embarked_winner_troops = combatants.select do |c|
      c.alive? && c.squad_id == winner_squad_id && winner_carrier_ids.include?(c.carrier_result_id)
    end

    remaining_enemy_structures = combatants.select do |c|
      c.terrain == 'Space' && c.carrier_result_id.nil? && c.alive? &&
        c.squad_id != winner_squad_id && c.capturable_or_blockable? &&
        !ignored_squads.include?(c.squad_id)
    end

    if %w[block capture].include?(action) && remaining_enemy_structures.any?
      remaining_enemy_structures.each do |target|
        next if specific_ids.any? && !specific_ids.include?(target.result_id)

        if action == 'capture'
          attempt_boarding_capture!(
            target: target,
            winner_squad_id: winner_squad_id,
            embarked_winner_troops: embarked_winner_troops,
            combatants: combatants,
            directives: directives,
            distance_km: distance_km
          )
        elsif action == 'block' && alive_capital_ships.any?
          target.blocked = true
        end
      end
    end

    unless ground_locked
      embarked_winner_troops.select { |c| c.alive? && !c.used_special_action }.each do |c|
        c.carrier_result_id = nil
      end
    end
  end

  # Para captura pós-espaço: alvo PRECISA já estar desabilitado por íons (blocked),
  # e a força de abordagem (tropas terrestres embarcadas e/ou Warriors) precisa vencer a guarnição inimiga.
  def attempt_boarding_capture!(target:, winner_squad_id:, embarked_winner_troops:, combatants:, directives:, distance_km:)
    return unless target.capturable_or_blockable?
    return unless target.blocked

    winner_dir = directives[winner_squad_id] || default_directive(winner_squad_id)
    return if (winner_dir[:ignored_squad_ids] || []).include?(target.squad_id)

    excluded = winner_dir[:excluded_targets] || []

    embarked_pool = embarked_winner_troops.select do |c|
      c.active_combatant? && GROUND_TYPES.include?(c.type) && c.type != 'Outpost' && !c.used_special_action &&
        excluded.none? { |ex| ex[:attacker_result_id] == c.result_id && ex[:target_result_id] == target.result_id }
    end
    free_warriors = combatants.select do |c|
      c.squad_id == winner_squad_id &&
        c.type == 'Warrior' &&
        c.carrier_result_id.nil? &&
        c.active_combatant? &&
        !c.used_special_action &&
        excluded.none? { |ex| ex[:attacker_result_id] == c.result_id && ex[:target_result_id] == target.result_id }
    end
    boarding_pool = (embarked_pool + free_warriors).uniq(&:uid)
    enemy_garrison = combatants.select { |c| c.carrier_result_id == target.result_id && c.alive? }

    return if boarding_pool.empty?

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

    boarding_pool.each { |c| c.used_special_action = true }

    if invasion_won
      target.state = :captured
      target.captor_id = winner_squad_id
      target.blocked = true
    end
  end

  # Combate interno de abordagem dentro de CapitalShip ou Facility (100% unidade x unidade)
  def resolve_boarding_invasion!(attackers:, defenders:, directives:, distance_km:)
    MAX_VOLLEYS.times do |_volley_idx|
      active_atk = attackers.select(&:active_combatant?)
      active_def = defenders.select(&:active_combatant?)

      return true if active_def.empty? && active_atk.any?
      return false if active_atk.empty?

      active_both = active_atk + active_def
      cmd_bonus_by_squad = active_both.group_by(&:squad_id).transform_values do |list|
        list.map(&:command_bonus).max.to_i > 0 ? 1.05 : 1.0
      end

      ordered_shooters = order_shooters(active_both, directives)
      shots_received = Hash.new(0)

      ordered_shooters.each do |shooter|
        next unless shooter.active_combatant?

        directive = directives[shooter.squad_id] || default_directive(shooter.squad_id)
        ignored_squads = directive[:ignored_squad_ids] || []
        excluded = directive[:excluded_targets] || []

        alive_enemies = active_both.select do |t|
          t.alive? &&
            t.squad_id != shooter.squad_id &&
            !ignored_squads.include?(t.squad_id) &&
            excluded.none? { |ex| ex[:attacker_result_id] == shooter.result_id && ex[:target_result_id] == t.result_id }
        end
        next if alive_enemies.empty?

        my_count = active_both.count { |c| c.alive? && c.squad_id == shooter.squad_id }
        eff_mode = effective_fire_mode(directive: directive, my_count: my_count, enemy_count: alive_enemies.size)

        target = pick_single_target(
          shooter: shooter,
          enemies: alive_enemies,
          directive: directive,
          use_ordnance: false,
          directives: directives,
          shots_received: shots_received,
          fire_mode: eff_mode
        )
        next unless target

        shots_received[target.uid] += 1
        splash_candidates = alive_enemies.reject { |e| e.uid == target.uid }
        apply_shooter_damage_to_target!(
          shooter: shooter,
          target: target,
          use_ordnance: false,
          cmd_mult: cmd_bonus_by_squad[shooter.squad_id] || 1.0,
          directive: directive,
          distance_km: [distance_km, 3].min,
          splash_candidates: splash_candidates,
          ion_only_disable: false,
          effective_ion_mode: 'destroy'
        )
      end
    end

    attackers.any?(&:active_combatant?) && defenders.none?(&:active_combatant?)
  end

  # ----------------------------------------------------------------------------
  # ESTÁGIO 2 — SOLO (GROUND: WARRIOR + INFANTRY + ARTILLERY + OUTPOST)
  # ----------------------------------------------------------------------------

  def resolve_stage_2_ground!(combatants, directives, distance_km)
    MAX_VOLLEYS.times do |volley_idx|
      volley_num = volley_idx + 1
      ground_units = combatants.select do |c|
        c.terrain == 'Ground' && c.carrier_result_id.nil? && c.alive? && !c.used_special_action
      end
      active_ground = ground_units.select(&:active_combatant?)

      break if active_ground.map(&:squad_id).uniq.size <= 1
      break if outpost_blockade_ready?(active_ground, directives)

      any_target = active_ground.any? do |g|
        candidate_enemies_for(g, combatants, directives, :stage_2).any?
      end
      break unless any_target

      process_retreats_by_squad!(ground_units, combatants, directives, volley_num, domain: :ground)

      active_ground = combatants.select do |c|
        c.terrain == 'Ground' && c.carrier_result_id.nil? && c.alive? && !c.used_special_action && c.active_combatant?
      end
      break if active_ground.map(&:squad_id).uniq.size <= 1
      break if outpost_blockade_ready?(active_ground, directives)

      execute_simultaneous_volley!(
        shooters: active_ground,
        all_combatants: combatants,
        directives: directives,
        volley_num: volley_num,
        distance_km: distance_km,
        stage: :stage_2
      )
    end

    resolve_post_ground_outpost_actions!(combatants, directives)
  end

  # Se todas as defesas terrestres inimigas (exceto Outpost) caíram e o vencedor
  # ordenou block/capture, encerra o combate terrestre para preservar o Outpost.
  def outpost_blockade_ready?(active_ground, directives)
    squads_with_active = active_ground.map(&:squad_id).uniq
    return false unless squads_with_active.size == 2

    squads_with_active.any? do |winner_sq|
      dir = directives[winner_sq] || default_directive(winner_sq)
      next false unless %w[block capture].include?(dir[:post_space_action])

      my_mobile = active_ground.select { |c| c.squad_id == winner_sq && c.type != 'Outpost' }
      next false if my_mobile.empty?
      next false if dir[:post_space_action] == 'capture' && my_mobile.none? { |c| c.type == 'Warrior' }

      enemy_active = active_ground.reject { |c| c.squad_id == winner_sq }
      next false if enemy_active.empty?

      next false unless enemy_active.all? { |e| e.type == 'Outpost' }

      specific_ids = dir[:capture_target_result_ids]
      enemy_active.all? { |e| specific_ids.empty? || specific_ids.include?(e.result_id) }
    end
  end

  # Pós-combate terrestre: bloqueio ou captura de Outposts inimigos sem exigir tropas embarcadas.
  # Warriors capturam Outposts cuja defesa terrestre já caiu no solo; unidades móveis bloqueiam se ordenado.
  def resolve_post_ground_outpost_actions!(combatants, directives)
    active_ground = combatants.select do |c|
      c.terrain == 'Ground' && c.carrier_result_id.nil? && c.alive? && c.active_combatant? && !c.used_special_action
    end
    mobile_ground = active_ground.reject { |c| c.type == 'Outpost' }
    mobile_squads = mobile_ground.map(&:squad_id).uniq
    return unless mobile_squads.size == 1

    winner_sq = mobile_squads.first
    dir = directives[winner_sq] || default_directive(winner_sq)
    action = dir[:post_space_action]
    return unless %w[block capture].include?(action)

    ignored_squads = dir[:ignored_squad_ids] || []
    excluded = dir[:excluded_targets] || []
    specific_ids = dir[:capture_target_result_ids]

    enemy_outposts = combatants.select do |t|
      t.type == 'Outpost' && t.terrain == 'Ground' && t.carrier_result_id.nil? &&
        t.alive? && t.squad_id != winner_sq &&
        !ignored_squads.include?(t.squad_id) &&
        (specific_ids.empty? || specific_ids.include?(t.result_id))
    end
    return if enemy_outposts.empty?

    available_warriors = mobile_ground.select { |c| c.squad_id == winner_sq && c.type == 'Warrior' && !c.used_special_action }

    enemy_outposts.each do |outpost|
      if action == 'capture'
        warrior = available_warriors.find do |w|
          !w.used_special_action &&
            excluded.none? { |ex| ex[:attacker_result_id] == w.result_id && ex[:target_result_id] == outpost.result_id }
        end
        next unless warrior

        warrior.used_special_action = true
        outpost.state = :captured
        outpost.captor_id = winner_sq
        outpost.blocked = true
      elsif action == 'block'
        outpost.blocked = true
      end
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

      target_terrain = domain == :space ? 'Space' : 'Ground'
      all_squad_domain = all_combatants.select { |c| c.squad_id == sq_id && c.terrain == target_terrain && c.carrier_result_id.nil? }
      initial_count = all_squad_domain.size
      lost_count = all_squad_domain.count { |c| %i[blasted captured].include?(c.state) || c.blocked }
      loss_ratio = initial_count > 0 ? (lost_count.to_f / initial_count) : 0.0

      avg_morale = active_squad_units.sum(&:morale).to_f / active_squad_units.size
      max_cmd = active_squad_units.map(&:command_bonus).max.to_i
      morale_threshold = (0.50 + ((avg_morale + max_cmd - 50) * 0.005)).clamp(0.40, 0.85)

      should_retreat = case policy
                       when 'immediate'
                         volley_num >= 2
                       when 'on_loss_threshold'
                         loss_ratio >= (directive[:retreat_loss_pct] / 100.0)
                       else
                         loss_ratio >= morale_threshold
                       end

      next unless should_retreat

      active_squad_units.select(&:can_flee).each do |unit|
        if policy == 'immediate'
          can_jump_now = (volley_num >= 3) || unit.speed >= 80 || unit.volleys_under_fire >= 1
          unit.state = :fled if can_jump_now
        else
          required_volleys = unit.speed >= 80 ? 2 : 3
          unit.state = :fled if unit.volleys_under_fire >= required_volleys
        end
      end
    end
  end

  # ----------------------------------------------------------------------------
  # EXECUÇÃO DE VOLEIO INDIVIDUALIZADO (AUTO: FOCUS SE EM DESVANTAGEM, SPREAD CASO CONTRÁRIO)
  # ----------------------------------------------------------------------------

  def execute_simultaneous_volley!(shooters:, all_combatants:, directives:, volley_num:, distance_km:, stage:)
    cmd_bonus_by_squad = shooters.group_by(&:squad_id).transform_values do |list|
      list.map(&:command_bonus).max.to_i > 0 ? 1.05 : 1.0
    end

    ordered_shooters = order_shooters(shooters, directives)
    volley_attacks = []
    shots_received = Hash.new(0)

    ordered_shooters.each do |shooter|
      enemies = candidate_enemies_for(shooter, all_combatants, directives, stage)
      next if enemies.empty?

      directive = directives[shooter.squad_id] || default_directive(shooter.squad_id)
      primary_enemy_squad = choose_enemy_squad(enemies)
      squad_enemies = enemies.select { |e| e.squad_id == primary_enemy_squad }

      use_ordnance = false
      if shooter.ordnance_charges > 0 && shooter.ordnance_attack > 0
        hold_types = directive[:hold_ordnance_for_types]
        use_ordnance = hold_types.empty? ? (volley_num == 1) : squad_enemies.any? { |e| hold_types.include?(e.type) }
      end

      my_count = shooters.count { |s| s.squad_id == shooter.squad_id && s.alive? }
      eff_mode = effective_fire_mode(directive: directive, my_count: my_count, enemy_count: squad_enemies.size)

      target = pick_single_target(
        shooter: shooter,
        enemies: squad_enemies,
        directive: directive,
        use_ordnance: use_ordnance,
        directives: directives,
        shots_received: shots_received,
        fire_mode: eff_mode
      )
      next unless target

      disable_active = (stage == :stage_1) &&
                       capture_or_block_disable_active?(shooter.squad_id, all_combatants, directives) &&
                       capture_target?(target, directive)

      ion_only = disable_active && squad_has_active_ion_units?(shooter.squad_id, all_combatants)
      use_ordnance = false if ion_only

      shots_received[target.uid] += 1
      shooter.ordnance_charges -= 1 if use_ordnance

      volley_attacks << {
        shooter: shooter,
        target: target,
        splash_candidates: squad_enemies.reject { |e| e.uid == target.uid },
        use_ordnance: use_ordnance,
        cmd_mult: cmd_bonus_by_squad[shooter.squad_id] || 1.0,
        ion_only_disable: ion_only,
        effective_ion_mode: disable_active ? 'disable' : 'destroy'
      }
    end

    volley_attacks.each do |atk|
      shooter = atk[:shooter]
      target  = atk[:target]
      next unless target.alive?

      directive = directives[shooter.squad_id] || default_directive(shooter.squad_id)
      apply_shooter_damage_to_target!(
        shooter: shooter,
        target: target,
        use_ordnance: atk[:use_ordnance],
        cmd_mult: atk[:cmd_mult],
        directive: directive,
        distance_km: distance_km,
        splash_candidates: atk[:splash_candidates],
        ion_only_disable: atk[:ion_only_disable],
        effective_ion_mode: atk[:effective_ion_mode]
      )
    end
  end

  def effective_fire_mode(directive:, my_count:, enemy_count:)
    mode = directive[:fire_mode]
    return mode if %w[spread focus].include?(mode)

    my_count < enemy_count ? 'focus' : 'spread'
  end

  def order_shooters(shooters, directives)
    shooters.sort_by do |s|
      dir = directives[s.squad_id] || default_directive(s.squad_id)
      prio_ids = dir[:entry_priority_result_ids]
      idx = prio_ids.index(s.result_id)
      prio_rank = idx.nil? ? 999 : idx
      [prio_rank, -(s.speed + s.acceleration), s.uid]
    end
  end

  def squad_has_active_capital_ship?(squad_id, all_combatants)
    all_combatants.any? do |c|
      c.squad_id == squad_id && c.terrain == 'Space' && c.carrier_result_id.nil? &&
        c.active_combatant? && c.type == 'CapitalShip'
    end
  end

  def squad_has_capture_force?(squad_id, all_combatants)
    has_warrior = all_combatants.any? do |c|
      c.squad_id == squad_id && c.type == 'Warrior' && c.active_combatant? && !c.used_special_action
    end
    return true if has_warrior

    active_carrier_ids = all_combatants.select do |c|
      c.squad_id == squad_id && c.terrain == 'Space' && c.carrier_result_id.nil? &&
        c.active_combatant? && %w[CapitalShip LightTransport].include?(c.type)
    end.map(&:result_id).uniq

    all_combatants.any? do |c|
      c.squad_id == squad_id && c.alive? && GROUND_TYPES.include?(c.type) && c.type != 'Outpost' &&
        active_carrier_ids.include?(c.carrier_result_id)
    end
  end

  def capture_disable_mode_for?(squad_id, all_combatants, directives)
    dir = directives[squad_id] || default_directive(squad_id)
    dir[:post_space_action] == 'capture' && squad_has_capture_force?(squad_id, all_combatants)
  end

  def block_disable_mode_for?(squad_id, all_combatants, directives)
    dir = directives[squad_id] || default_directive(squad_id)
    dir[:post_space_action] == 'block' && squad_has_active_capital_ship?(squad_id, all_combatants)
  end

  def capture_or_block_disable_active?(squad_id, all_combatants, directives)
    capture_disable_mode_for?(squad_id, all_combatants, directives) ||
      block_disable_mode_for?(squad_id, all_combatants, directives)
  end

  def capture_target?(target, directive)
    return false unless target.capturable_or_blockable?

    specific_ids = directive[:capture_target_result_ids]
    specific_ids.empty? || specific_ids.include?(target.result_id)
  end

  def squad_has_active_ion_units?(squad_id, all_combatants)
    all_combatants.any? do |c|
      c.squad_id == squad_id && c.terrain == 'Space' && c.carrier_result_id.nil? &&
        c.active_combatant? && c.ion_attack > 0
    end
  end

  def candidate_enemies_for(shooter, all_combatants, directives, stage)
    directive      = directives[shooter.squad_id] || default_directive(shooter.squad_id)
    ignored_squads = directive[:ignored_squad_ids] || []
    excluded       = directive[:excluded_targets] || []

    case stage
    when :stage_1
      disable_for_capture = capture_disable_mode_for?(shooter.squad_id, all_combatants, directives)
      disable_for_block   = block_disable_mode_for?(shooter.squad_id, all_combatants, directives)
      has_ion_allies      = squad_has_active_ion_units?(shooter.squad_id, all_combatants)

      all_combatants.select do |t|
        next false unless t.terrain == 'Space' && t.carrier_result_id.nil? && t.alive? && t.squad_id != shooter.squad_id
        next false if ignored_squads.include?(t.squad_id)
        next false if excluded.any? { |ex| ex[:attacker_result_id] == shooter.result_id && ex[:target_result_id] == t.result_id }

        if (disable_for_capture || disable_for_block) && capture_target?(t, directive)
          # Só poupa o alvo bloqueado se o atacante ainda tiver condição de capturá-lo ou bloqueá-lo
          next false if t.blocked

          other_active = all_combatants.any? do |o|
            o.terrain == 'Space' && o.carrier_result_id.nil? && o.active_combatant? &&
              o.squad_id == t.squad_id && !capture_target?(o, directive)
          end
          next false if other_active

          next false if disable_for_capture && has_ion_allies && shooter.ion_attack <= 0
        end

        true
      end
    when :stage_2
      preserve_outpost = %w[block capture].include?(directive[:post_space_action])

      all_combatants.select do |t|
        next false unless t.terrain == 'Ground' && t.carrier_result_id.nil? && t.alive? && !t.used_special_action && t.squad_id != shooter.squad_id
        next false if ignored_squads.include?(t.squad_id)
        next false if excluded.any? { |ex| ex[:attacker_result_id] == shooter.result_id && ex[:target_result_id] == t.result_id }

        if preserve_outpost && t.type == 'Outpost' && capture_target?(t, directive)
          other_ground_defenders = all_combatants.any? do |o|
            o.terrain == 'Ground' && o.carrier_result_id.nil? && o.active_combatant? &&
              !o.used_special_action && o.squad_id == t.squad_id && o.type != 'Outpost'
          end
          next false if other_ground_defenders
        end

        true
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

  def pick_single_target(shooter:, enemies:, directive:, use_ordnance:, directives:, shots_received:, fire_mode:)
    return nil if enemies.empty?

    ordered = sort_targets_for_shooter(
      shooter: shooter,
      enemies: enemies,
      directive: directive,
      use_ordnance: use_ordnance,
      directives: directives,
      shots_received: shots_received,
      fire_mode: fire_mode
    )
    ordered.first
  end

  def sort_targets_for_shooter(shooter:, enemies:, directive:, use_ordnance:, directives:, shots_received:, fire_mode:)
    custom_order = directive[:target_priority_types]
    focal_groups = build_focal_groups_for(shooter: shooter, custom_order: custom_order, use_ordnance: use_ordnance)

    enemy_sq = enemies.first.squad_id
    enemy_dir = directives[enemy_sq] || default_directive(enemy_sq)
    protected_ids = enemy_dir[:protect_result_ids]
    has_active_escorts = protected_ids.any? && enemies.any? { |e| %w[Interceptor Fighter].include?(e.type) && e.active_combatant? }

    enemies.sort_by do |t|
      band_idx = focal_groups.index { |band| band.include?(t.type) } || 99
      escort_penalty = (has_active_escorts && protected_ids.include?(t.result_id)) ? 2 : 0
      active_rank = t.active_combatant? ? 0 : 1

      if fire_mode == 'focus'
        [band_idx + escort_penalty, active_rank, t.hp_total, t.result_id, t.uid]
      else
        [band_idx + escort_penalty, active_rank, shots_received[t.uid], t.hp_total, t.result_id, t.uid]
      end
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
  # CÁLCULO DE DANO (1x1 PARA LASER/ÍON + CLEAVE DE 12% ORDNANCE E 15% SIEGE)
  # ----------------------------------------------------------------------------

  def apply_shooter_damage_to_target!(shooter:, target:, use_ordnance:, cmd_mult:, directive:, distance_km:, splash_candidates: [], ion_only_disable: false, effective_ion_mode: 'destroy')
    return unless target&.alive?

    vet_mult = 1.0 + ([shooter.level - 1, 0].max * 0.03).clamp(0.0, 0.30)
    dist_mods = distance_modifiers_for(shooter: shooter, distance_km: distance_km)
    ion_mode = ion_only_disable ? 'disable' : effective_ion_mode

    raw_laser = ion_only_disable ? 0.0 : (shooter.laser_attack * LASER_BASE_MULT * rand(0.95..1.05) * vet_mult * cmd_mult * dist_mods[:laser])
    raw_ion   = shooter.ion_attack * ION_BASE_MULT * rand(0.95..1.05) * vet_mult * cmd_mult
    raw_ord   = (!ion_only_disable && use_ordnance) ? (shooter.ordnance_attack * ORDNANCE_BASE_MULT * rand(0.95..1.05) * vet_mult * cmd_mult * dist_mods[:ordnance]) : 0.0

    # Bônus/penalidade específicos de Outpost no solo
    ord_mult = (shooter.type == 'Artillery' && target.type == 'Outpost') ? 1.75 : 1.0

    target.volleys_under_fire += 1
    preserve_for_capture = (ion_mode == 'disable') && should_preserve_target_hull?(target, directive)

    evasion = compute_evasion(shooter: shooter, target: target, is_ordnance: false, distance_km: distance_km)
    ord_evasion = compute_evasion(shooter: shooter, target: target, is_ordnance: true, distance_km: distance_km)

    if raw_ord > 0.1
      eff_ord = [raw_ord * ord_mult * (1.0 - ord_evasion), 0.0].max
      apply_hull_shield_damage!(target: target, damage: eff_ord, preserve_hull: preserve_for_capture)

      apply_ordnance_cleave!(
        primary_target: target,
        splash_damage: eff_ord * ORDNANCE_CLEAVE_RATIO,
        candidates: splash_candidates,
        directive: directive,
        ion_mode: ion_mode
      )
    end

    if raw_ion > 0.1 && target.alive?
      eff_ion = [raw_ion * (1.0 - evasion), 0.0].max

      if target.shield > 0
        absorbed = [target.shield.to_f, eff_ion].min
        target.shield = [target.shield - absorbed.round, 0].max
        leftover_ion = eff_ion - absorbed

        if target.shield <= 0
          if ion_mode == 'disable' && target.capturable_or_blockable? && target.hull > 0
            target.blocked = true
          elsif leftover_ion > 0 && !ion_only_disable
            apply_hull_shield_damage!(target: target, damage: leftover_ion * 0.50, preserve_hull: preserve_for_capture)
          end
        end
      elsif ion_mode == 'disable' && target.capturable_or_blockable? && target.hull > 0
        target.blocked = true
      elsif !ion_only_disable
        apply_hull_shield_damage!(target: target, damage: eff_ion * 0.50, preserve_hull: preserve_for_capture)
      end
    end

    if raw_laser > 0.1 && target.alive?
      return if ion_mode == 'disable' && target.blocked

      laser_mult = 1.0

      if ANTI_CAPITAL_TYPES.include?(target.type) && !ANTI_CAPITAL_TYPES.include?(shooter.type)
        laser_mult *= 0.25
      end

      # Balanceamento de Outpost no solo: vulnerável a Artillery, forte contra Infantry
      if shooter.type == 'Artillery' && target.type == 'Outpost'
        laser_mult *= 1.75
      elsif shooter.type == 'Outpost' && target.type == 'Infantry'
        laser_mult *= 1.50
      elsif shooter.type == 'Infantry' && target.type == 'Outpost'
        laser_mult *= 0.50
      elsif shooter.type == 'Outpost' && target.type == 'Artillery'
        laser_mult *= 0.75
      end

      if shooter.type == 'Warrior' && target.type == 'Warrior' && shooter.force_power > target.force_power
        force_diff = shooter.force_power - target.force_power
        laser_mult += (force_diff * 0.0025).clamp(0.0, 0.25)
      end

      siege_bonus = 0.0
      if target.terrain == 'Ground' && shooter.siege_power > 0 && target.armor_class >= 2
        siege_bonus = shooter.siege_power * 1.5
        siege_bonus *= 1.5 if shooter.type == 'Artillery' && target.type == 'Outpost'
      end

      net_laser = [raw_laser * laser_mult * (1.0 - evasion) + siege_bonus, 0.0].max
      apply_hull_shield_damage!(target: target, damage: net_laser, preserve_hull: preserve_for_capture)

      if siege_bonus > 0.0
        apply_siege_cleave!(
          splash_damage: siege_bonus * SIEGE_CLEAVE_RATIO,
          candidates: splash_candidates,
          directive: directive,
          ion_mode: ion_mode
        )
      end
    end
  end

  def apply_ordnance_cleave!(primary_target:, splash_damage:, candidates:, directive:, ion_mode: 'destroy')
    return if splash_damage <= 0.1 || candidates.blank?

    alive_secondary = candidates.select { |c| c.alive? && c.uid != primary_target.uid }
    return if alive_secondary.empty?

    targets = alive_secondary.sort_by do |c|
      same_type_rank = (c.type == primary_target.type) ? 0 : 1
      [same_type_rank, c.hp_total, c.uid]
    end.first(ORDNANCE_CLEAVE_MAX_TARGETS)

    targets.each do |sec_target|
      preserve = (ion_mode == 'disable') && should_preserve_target_hull?(sec_target, directive)
      apply_hull_shield_damage!(target: sec_target, damage: splash_damage, preserve_hull: preserve)
    end
  end

  def apply_siege_cleave!(splash_damage:, candidates:, directive:, ion_mode: 'destroy')
    return if splash_damage <= 0.1 || candidates.blank?

    alive_ground_secondary = candidates.select { |c| c.alive? && c.terrain == 'Ground' }
    return if alive_ground_secondary.empty?

    targets = alive_ground_secondary.sort_by do |c|
      type_rank = %w[Infantry Artillery].include?(c.type) ? 0 : 1
      [type_rank, c.hp_total, c.uid]
    end.first(SIEGE_CLEAVE_MAX_TARGETS)

    targets.each do |sec_target|
      preserve = (ion_mode == 'disable') && should_preserve_target_hull?(sec_target, directive)
      apply_hull_shield_damage!(target: sec_target, damage: splash_damage, preserve_hull: preserve)
    end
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
      laser_mod = if %w[CapitalShip Facility Artillery Outpost].include?(shooter.type)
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
      target.state = :blasted
    end
  end

  # ----------------------------------------------------------------------------
  # CONSOLIDAÇÃO FINAL NO RESULT (blasted, fled, captured, captor_id, blocked)
  # ----------------------------------------------------------------------------

  def consolidate_results!(planet_results, combatants, manual_flags, directives)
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
      can_flee = can_move || res.carrier_id.present?

      blasted = units.count { |u| u.state == :blasted }.clamp(0, qty)
      fled    = can_flee ? units.count { |u| u.state == :fled }.clamp(0, qty - blasted) : 0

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

      if fled > 0
        dir = directives[res.squad_id]
        dest_id = dir && dir[:retreat_destination_planet_id]
        attrs[:destination_id] = dest_id if dest_id.present?
      end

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
    return 'Ground' if GROUND_TYPES.include?(unit&.type)

    'Space'
  end

  def parse_distance_km(description)
    match = description.to_s.match(/(\d+)\s*km/i)
    match ? match[1].to_i.clamp(3, 7) : 5
  end
end