module ApplicationHelper
  def show(fleet)
    params = +''
    params << xwsg_unit_icon(fleet)
    params << ERB::Util.html_escape(xwsg_format_unit_label(fleet))
    params << " <span style='color:#facc15;'>[#{xwsg_format_production_status(fleet)}%]</span>" if fleet.respond_to?(:in_production?) && fleet.in_production?
    params << " <span style='color:#f8fafc;'>+#{ERB::Util.html_escape(fleet.armament.acronym)}</span>" if fleet.respond_to?(:armament) && fleet.armament
    params << " <span style='color:#f87171; font-weight:700;' title='Unidade bloqueada neste turno'>🔒[BLOQUEADA]</span>" if xwsg_fleet_blocked?(fleet)
    params.html_safe
  end

  def show_fog(fleet)
    in_prod = fleet.respond_to?(:in_production?) && fleet.in_production?
    label = if in_prod
              "#{fleet.name} [#{xwsg_format_production_status(fleet)}%]"
            elsif xwsg_non_groupable?(fleet)
              xwsg_format_unit_label(fleet)
            else
              qty = fleet.respond_to?(:final_quantity) ? fleet.final_quantity : fleet.try(:quantity)
              "#{qty} #{fleet.name}"
            end

    params = +''
    params << xwsg_unit_icon(fleet)
    params << ERB::Util.html_escape(label)
    params << " <span style='color:#f8fafc;'>+#{ERB::Util.html_escape(fleet.armament.acronym)}</span>" if fleet.respond_to?(:armament) && fleet.armament
    params << " <span style='color:#f87171; font-weight:700;' title='Unidade bloqueada neste turno'>🔒[BLOQUEADA]</span>" if xwsg_fleet_blocked?(fleet)
    params.html_safe
  end

  def style(fleet)
    squad_color = fleet.squad&.color.presence || '#e2e8f0'
    styles = ["color: #{squad_color}; display: inline-flex; align-items: center; gap: 4px; line-height: 1.25; vertical-align: middle;"]

    case xwsg_unit_type_for(fleet)
    when 'Facility'
      styles << "font-weight: 700; font-size: 11px; border: 1px solid #{squad_color}; border-radius: 3px; padding: 1px 5px; background: rgba(15, 23, 42, 0.92); margin-bottom: 2px;"
    when 'Outpost'
      styles << "font-weight: 700; font-size: 11px; border: 1px solid #{squad_color}; border-radius: 3px; padding: 1px 5px; background: rgba(146, 64, 14, 0.25); margin-bottom: 2px;"
    when 'CapitalShip'
      styles << 'font-weight: 700; font-size: 11px; letter-spacing: 0.3px;'
    when 'Warrior'
      styles << "font-weight: 700; font-style: italic; font-size: 11px; letter-spacing: 0.4px; text-shadow: 0 0 6px #{squad_color};"
    when 'Recon'
      styles << 'font-weight: 500; font-size: 10.5px; font-style: italic; opacity: 0.92; border-bottom: 1px dashed rgba(56, 189, 248, 0.75);'
    when 'Artillery', 'GroundArmy'
      styles << "font-weight: 600; font-size: 10.5px; border-bottom: 1px dotted #{squad_color}; background: rgba(146, 64, 14, 0.25); padding: 1px 0; border-radius: 2px 2px 0 0;"
    when 'Infantry', 'Trooper'
      styles << "font-weight: 500; font-size: 10.5px; border-bottom: 1px dotted #{squad_color}; background: rgba(146, 64, 14, 0.25); padding: 1px 0; border-radius: 2px 2px 0 0;"
    when 'LightTransport', 'HeavyTransport'
      styles << 'font-weight: 600; font-size: 10.5px;'
    else
      styles << 'font-weight: 500; font-size: 10.5px;'
    end

    if fleet.respond_to?(:in_production?) && fleet.in_production?
      styles << 'border: 1px dashed rgba(250, 204, 21, 0.75); padding: 1px 4px; border-radius: 3px; opacity: 0.85;'
    end

    if xwsg_fleet_blocked?(fleet)
      styles << 'border: 1px dashed rgba(248, 113, 113, 0.85); background: rgba(127, 29, 29, 0.28); padding: 1px 4px; border-radius: 3px; opacity: 0.82;'
    end

    styles.join(' ')
  end

  def xwsg_fleet_group_style(fleet)
    squad_color = fleet.squad&.color.presence || '#e2e8f0'
    styles = ["color: #{squad_color}; display: inline-flex; align-items: center; gap: 4px; line-height: 1.25; vertical-align: middle;"]

    case xwsg_unit_type_for(fleet)
    when 'Facility'
      styles << "font-weight: 700; font-size: 11px; border: 1px solid #{squad_color}; border-radius: 3px; padding: 1px 5px; background: rgba(15, 23, 42, 0.92);"
    when 'Outpost'
      styles << "font-weight: 700; font-size: 11px; border: 1px solid #{squad_color}; border-radius: 3px; padding: 1px 5px; background: rgba(146, 64, 14, 0.25);"
    when 'CapitalShip'
      styles << 'font-weight: 700; font-size: 11px; letter-spacing: 0.3px;'
    when 'Warrior'
      styles << "font-weight: 700; font-style: italic; font-size: 11px; letter-spacing: 0.4px; text-shadow: 0 0 6px #{squad_color};"
    when 'Recon'
      styles << 'font-weight: 500; font-size: 10.5px; font-style: italic; opacity: 0.92; border-bottom: 1px dashed rgba(56, 189, 248, 0.75);'
    when 'Artillery', 'GroundArmy'
      styles << "font-weight: 600; font-size: 10.5px; border-bottom: 1px dotted #{squad_color}; background: rgba(146, 64, 14, 0.25); padding: 1px 0; border-radius: 2px 2px 0 0;"
    when 'Infantry', 'Trooper'
      styles << "font-weight: 500; font-size: 10.5px; border-bottom: 1px dotted #{squad_color}; background: rgba(146, 64, 14, 0.25); padding: 1px 0; border-radius: 2px 2px 0 0;"
    when 'LightTransport', 'HeavyTransport'
      styles << 'font-weight: 600; font-size: 10.5px;'
    else
      styles << 'font-weight: 500; font-size: 10.5px;'
    end

    styles.join(' ')
  end

  def xwsg_fleet_group_header(fleets, quantity_method: :quantity, include_moving: true)
    first = fleets.first
    unit_name = first.try(:name) || first.try(:unit)&.name || ''
    non_groupable = xwsg_non_groupable?(first)

    total_count = if non_groupable
                    fleets.size
                  else
                    fleets.sum { |f| f.try(quantity_method).to_i }
                  end

    label = non_groupable ? "#{unit_name} (x#{total_count})" : "#{total_count} #{unit_name}"

    moving_count = if include_moving
                     fleets.select { |f| f.respond_to?(:destination) && f.destination.present? }
                           .sum { |f| non_groupable ? 1 : f.try(quantity_method).to_i }
                   else
                     0
                   end

    html = +''
    html << xwsg_unit_icon(first)
    html << ERB::Util.html_escape(label)
    html << " <span class='fleet-destination'>➔ #{moving_count}</span>" if moving_count > 0
    html.html_safe
  end

  def tip(fleet)
    setups = Setup.current
    unit = fleet.try(:unit)
    u_type = xwsg_unit_type_for(fleet)
    labels = xwsg_contextual_stat_labels(u_type)
    lines = []

    # 1. CABEÇALHO & ECONOMIA
    header_title = xwsg_format_unit_label(fleet).upcase
    category_tag = xwsg_unit_category_label(u_type)
    credits = unit&.credits || fleet.try(:credits) || 0
    prod_time = unit&.producing_time || fleet.try(:producing_time) || 0
    influence = fleet.try(:influence) || unit&.influence_ratio || 0

    lines << "<div style='border-bottom: 1px solid rgba(56,189,248,0.3); padding-bottom: 5px; margin-bottom: 6px;'>"
    lines << "<div style='display: flex; align-items: center; justify-content: space-between; gap: 8px;'>"
    lines << "<strong style='color: #38bdf8; font-size: 12px; letter-spacing: 0.4px;'>#{ERB::Util.html_escape(header_title)}</strong>"
    lines << "<span style='background: rgba(56,189,248,0.14); border: 1px solid rgba(56,189,248,0.35); color: #7dd3fc; font-size: 9px; font-weight: 700; padding: 1px 5px; border-radius: 3px; letter-spacing: 0.5px;'>#{category_tag}</span>"
    lines << "</div>"
    lines << "<div style='color: #94a3b8; font-size: 10px; margin-top: 2px;'>Custo: <b style='color:#e2e8f0;'>#{credits} cr</b> &nbsp;•&nbsp; Tempo: <b style='color:#e2e8f0;'>#{prod_time}t</b> &nbsp;•&nbsp; Influência: <b style='color:#e2e8f0;'>#{influence}</b></div>"
    lines << "</div>"

    # 2. BLOCO 1: VITALIDADE, DEFESA & MORAL (INICIATIVA)
    lines << xwsg_render_vitality_block(fleet, unit, labels)

    # 3. BLOCO 2: ARSENAL & CÁLCULO DE ARMAMENTOS ACOPLADOS
    armament = fleet.respond_to?(:armament) ? fleet.armament : nil
    attacks = xwsg_render_attack_strip(unit, armament, labels)
    lines << attacks if attacks.present?

    # 4. BLOCO 3: CINEMÁTICA & ATRIBUTOS TÁTICOS DE BATALHA
    stat_items = xwsg_build_battle_stats(fleet, unit, u_type, armament)
    if stat_items.any?
      lines << "<div style='background: rgba(15,23,42,0.45); border: 1px solid rgba(71,85,105,0.35); border-radius: 4px; padding: 5px 7px; display: grid; grid-template-columns: 1fr 1fr; gap: 3px 10px; font-size: 10px; line-height: 1.4;'>"
      lines << stat_items.join
      lines << "</div>"
    end

    role_function = xwsg_unit_role_function(u_type)
    if role_function.present?
      lines << "<div style='font-size: 10px; margin-top: 4px; color: #cbd5e1;'>• <b>Função:</b> #{role_function}</div>"
    end

    # 5. EQUIPAMENTOS E STATUS OPERACIONAL
    badges = []
    has_radar = fleet.respond_to?(:radar?) && fleet.radar?
    has_armory = fleet.respond_to?(:armory?) ? fleet.armory? : unit&.try(:armory?)
    in_prod = fleet.respond_to?(:in_production?) && fleet.in_production?
    is_builder = fleet.respond_to?(:builder?) && fleet.builder?
    is_blocked = xwsg_fleet_blocked?(fleet)
    is_restricted_jump = xwsg_fleet_restricted_jump?(fleet, unit)

    badges << "<div style='color: #f87171;'>🔒 <b>Status:</b> Bloqueada (inativa neste turno)</div>" if is_blocked
    badges << "<div style='color: #fbbf24;'>🧭 <b>Salto:</b> Apenas sistemas aliados</div>" if is_restricted_jump
    if armament
      arm_bonus_text = xwsg_armament_bonus_summary(armament)
      badges << "<div style='color: #facc15;'>⚡ <b>Armamento:</b> #{ERB::Util.html_escape(armament.name)}#{arm_bonus_text}</div>"
    end
    badges << "<div style='color: #38bdf8;'>📡 <b>Radar:</b> Sensores de Longo Alcance</div>" if has_radar
    badges << "<div style='color: #4ade80;'>✚ <b>Armorial:</b> Reabastece Unidades</div>" if has_armory
    badges << "<div style='color: #fbbf24;'>⚙ <b>Status:</b> Em Construção/Reparo (#{xwsg_format_production_status(fleet)}%)</div>" if in_prod

    if (is_builder && !%w[Facility Outpost].include?(u_type)) || (u_type == setups.builder_unit && %w[Facility Outpost].include?(u_type))
      badges << "<div style='color: #38bdf8;'>🛠 <b>Unidade Construtora</b> (Mínimo: #{setups.minimum_fleet_for_build})</div>"
    end

    if badges.any?
      lines << "<div style='margin-top: 5px; padding-top: 5px; border-top: 1px dashed rgba(148,163,184,0.25); font-size: 10px; line-height: 1.45;'>#{badges.join}</div>"
    end

    # 6. PERFIL DA UNIDADE E DESCRIÇÃO DA CLASSE
    custom_desc = xwsg_custom_unit_description(fleet)
    if custom_desc.present?
      lines << "<div style='margin-top: 6px; padding: 5px 6px; background: rgba(56,189,248,0.08); border-left: 2px solid #38bdf8; border-radius: 2px; color: #f1f5f9; font-size: 10px; white-space: normal;'><b>Perfil:</b> #{ERB::Util.html_escape(custom_desc)}</div>"
    end

    if unit&.description.present?
      lines << "<div style='margin-top: 5px; padding-top: 4px; border-top: 1px dashed rgba(148,163,184,0.2); color: #94a3b8; font-size: 9.5px; font-style: italic; white-space: normal;'>#{ERB::Util.html_escape(unit.description)}</div>"
    end

    lines.join
  end

  def show_result(fleet)
    setup = Setup.current
    return '' unless setup.nil? || setup.manual_combats_enabled?

    info = +''
    if fleet.class.name == 'Result'
      if fleet.round != @round
        info << " [#{fleet.blasted}d]" if fleet.blasted.to_i > 0
        info << " [#{fleet.fled}f]" if fleet.fled.to_i > 0
        info << " [#{fleet.captured}c]" if fleet.captured.to_i > 0
        info << " (Capturador: #{fleet.captor.name})" if fleet.captor
      end
    elsif fleet.results.any?
      result = fleet.results.last
      if result.round == @round
        info << " [#{result.blasted}d]" if result.blasted.to_i > 0
        info << " [#{result.fled}f]" if result.fled.to_i > 0
        info << " [#{result.captured}c]" if result.captured.to_i > 0
      end
    end
    info
  end

  def xwsg_format_production_status(fleet)
    format('%.2f', fleet.try(:production_status).to_f).tr('.', ',')
  end

  def xwsg_fleet_blocked?(fleet)
    return false unless fleet

    if fleet.respond_to?(:blocked?)
      !!fleet.blocked?
    else
      !!fleet.try(:blocked)
    end
  end

  def xwsg_fleet_restricted_jump?(fleet, unit = nil)
    return false unless fleet

    if fleet.respond_to?(:restricted_to_friendly_planets?)
      !!fleet.restricted_to_friendly_planets?
    elsif unit.respond_to?(:restricted_to_friendly_planets?)
      !!unit.restricted_to_friendly_planets?
    else
      false
    end
  end

  def xwsg_unit_icon(fleet)
    svg_inner = case xwsg_unit_type_for(fleet)
                when 'Facility', 'Outpost'
                  '<polygon points="12,2 21,7 21,17 12,22 3,17 3,7" fill="none" stroke="currentColor" stroke-width="2.2"/><circle cx="12" cy="12" r="3" fill="currentColor"/>'
                when 'Warrior'
                  '<polygon points="12,2 14.9,8.6 22,9.3 16.6,14 18.2,21 12,17.3 5.8,21 7.4,14 2,9.3 9.1,8.6" fill="currentColor"/>'
                when 'Recon'
                  '<circle cx="12" cy="12" r="8" fill="none" stroke="currentColor" stroke-width="2" stroke-dasharray="3 2"/><circle cx="12" cy="12" r="2.5" fill="currentColor"/>'
                else
                  nil
                end

    return '' unless svg_inner

    "<svg viewBox='0 0 24 24' width='11' height='11' style='flex-shrink:0;' aria-hidden='true'>#{svg_inner}</svg>"
  end

  def xwsg_contextual_stat_labels(u_type)
    case u_type
    when 'Warrior'
      {
        shield: 'Escudo Pessoal',
        hull: 'HP',
        armor: 'Armadura',
        laser: 'Sabre / Combate',
        ion: 'Íon',
        ordnance: 'Explosivos'
      }
    when 'Infantry', 'Trooper', 'GroundArmy'
      {
        shield: 'Escudo',
        hull: 'HP',
        armor: 'Armadura',
        laser: 'Combate',
        ion: 'Íon',
        ordnance: 'Explosivos'
      }
    when 'Artillery', 'Armor', 'Cavalry'
      {
        shield: 'Escudo Repulsor',
        hull: 'Estrutura',
        armor: 'Blindagem',
        laser: 'Poder de Fogo',
        ion: 'Íon',
        ordnance: 'Mísseis / Salva'
      }
    when 'Facility', 'DefenseSystem', 'Outpost'
      {
        shield: 'Shield Orbital',
        hull: 'Hull',
        armor: 'Blindagem',
        laser: 'Turbolasers',
        ion: 'Canhões Íon',
        ordnance: 'Lançadores'
      }
    else
      {
        shield: 'Shield',
        hull: 'Hull',
        armor: 'Blindagem',
        laser: 'Laser',
        ion: 'Íon',
        ordnance: 'Ogivas'
      }
    end
  end

  def xwsg_render_vitality_block(fleet, unit, labels)
    unit_shield = unit&.shield.to_i
    unit_hull = unit&.hull.to_i
    armor = unit&.try(:armor_class).to_i
    morale = unit&.try(:morale).to_i

    html = +"<div style='background: rgba(15,23,42,0.75); border: 1px solid rgba(71,85,105,0.45); border-radius: 4px; padding: 5px 7px; margin-bottom: 6px;'>"

    if xwsg_non_groupable?(fleet)
      current_shield = fleet.respond_to?(:shield) && !fleet.shield.nil? ? fleet.shield.to_i : unit_shield
      current_hull = fleet.respond_to?(:hull) && !fleet.hull.nil? ? fleet.hull.to_i : unit_hull

      html << xwsg_render_integrity_bar(labels[:shield].upcase, current_shield, unit_shield, '#38bdf8') if unit_shield > 0
      html << xwsg_render_integrity_bar(labels[:hull].upcase, current_hull, unit_hull, xwsg_hull_status_color(current_hull, unit_hull))
    else
      vital_parts = []
      vital_parts << "<span><span style='color:#38bdf8;'>■</span> <b>#{labels[:shield]}:</b> #{unit_shield}</span>" if unit_shield > 0
      vital_parts << "<span><span style='color:#4ade80;'>■</span> <b>#{labels[:hull]}:</b> #{unit_hull}</span>"
      html << "<div style='display: flex; flex-wrap: wrap; gap: 10px; font-size: 10px; margin-bottom: 4px;'>#{vital_parts.join}</div>"
    end

    sub_parts = []
    sub_parts << "<span>🛡 <b>#{labels[:armor]} (AC):</b> <span style='color:#e2e8f0;'>#{armor}</span></span>" if armor > 0
    sub_parts << "<span>⚡ <b>Moral (Inic.):</b> <span style='color:#facc15;'>#{morale}%</span></span>" if morale > 0

    if sub_parts.any?
      html << "<div style='display: flex; justify-content: space-between; gap: 8px; padding-top: 3px; border-top: 1px dashed rgba(148,163,184,0.2); font-size: 9.5px; color: #cbd5e1;'>#{sub_parts.join}</div>"
    end

    html << '</div>'
    html
  end

  def xwsg_render_attack_strip(unit, armament, labels)
    return nil unless unit

    laser = unit.try(:laser_attack).to_i
    ion = unit.try(:ion_attack).to_i
    base_ordnance = unit.try(:ordnance_attack).to_i
    arm_ordnance = armament&.try(:ordnance_attack).to_i
    total_ordnance = base_ordnance + arm_ordnance

    return nil if laser <= 0 && ion <= 0 && total_ordnance <= 0

    parts = []
    parts << "<span style='color:#f87171;'>⚔ <b>#{labels[:laser]}:</b> #{laser}</span>" if laser > 0
    parts << "<span style='color:#38bdf8;'>⚡ <b>#{labels[:ion]}:</b> #{ion}</span>" if ion > 0

    if total_ordnance > 0
      if arm_ordnance > 0
        parts << "<span style='color:#fbbf24;'>🚀 <b>#{labels[:ordnance]}:</b> #{base_ordnance} <span style='color:#fde047;'>+#{arm_ordnance} = #{total_ordnance}</span></span>"
      else
        parts << "<span style='color:#fbbf24;'>🚀 <b>#{labels[:ordnance]}:</b> #{base_ordnance}</span>"
      end
    end

    "<div style='display: flex; flex-wrap: wrap; gap: 6px 10px; background: rgba(239,68,68,0.08); border: 1px solid rgba(239,68,68,0.25); border-radius: 4px; padding: 4px 7px; margin-bottom: 6px; font-size: 10px;'>#{parts.join}</div>"
  end

  def xwsg_build_battle_stats(fleet, unit, u_type, armament)
    items = []
    capacity = unit&.capacity || fleet.try(:capacity)
    used_cap = fleet.respond_to?(:used_capacity) ? fleet.used_capacity : nil
    weight = unit&.weight.to_i
    maneuverability = unit&.try(:maneuverability).to_i
    speed = unit&.try(:speed).to_i
    acceleration = unit&.try(:acceleration).to_i
    hyperdrive = unit&.try(:hyperdrive).to_i
    siege = unit&.try(:siege_power).to_i
    force = unit&.try(:force_power).to_i
    command = unit&.try(:command_bonus).to_i
    rank = unit&.try(:rank).to_i
    counter_bonus = xwsg_armament_countermeasure?(armament) ? 15 : 0

    unless %w[Facility DefenseSystem Outpost].include?(u_type)
      items << xwsg_stat_cell('Velocidade', speed) if speed > 0
      items << xwsg_stat_cell('Aceleração', acceleration) if acceleration > 0
      if maneuverability > 0 || counter_bonus > 0
        agility_text = counter_bonus > 0 ? "#{maneuverability} (+#{counter_bonus} Ct = #{maneuverability + counter_bonus})" : maneuverability.to_s
        items << xwsg_stat_cell('Agilidade', agility_text, counter_bonus > 0 ? '#fde047' : '#e2e8f0')
      end
    end

    items << xwsg_stat_cell('Poder da Força', force, '#c084fc') if force > 0
    items << xwsg_stat_cell('Comando', "+#{command}", '#38bdf8') if command > 0
    items << xwsg_stat_cell('Cerco', siege, '#fb923c') if siege > 0
    items << xwsg_stat_cell('Rank', rank, '#fbbf24') if rank > 0
    items << xwsg_stat_cell('XP', fleet.level, '#4ade80') if fleet.respond_to?(:level) && fleet.level.to_i > 0

    items << xwsg_stat_cell('Carga', used_cap ? "#{used_cap}/#{capacity}t" : "#{capacity}t") if capacity.to_i > 0
    items << xwsg_stat_cell('Hyperdrive', "Classe #{hyperdrive}") if hyperdrive > 0
    items << xwsg_stat_cell('Peso', "#{weight}t") if weight > 0 && %w[Fighter Interceptor Bomber Recon Warrior Infantry Artillery Trooper GroundArmy].include?(u_type)

    items
  end

  def xwsg_armament_countermeasure?(armament)
    return false unless armament

    acronym = armament.try(:acronym).to_s
    name = armament.try(:name).to_s
    desc = armament.try(:description).to_s
    acronym.include?('Ct') || name.include?('Counter') || desc.include?('Countermeasure')
  end

  def xwsg_armament_bonus_summary(armament)
    bonuses = []
    ord = armament.try(:ordnance_attack).to_i
    bonuses << "+#{ord} Ogivas" if ord > 0
    bonuses << '+15 Evasão' if xwsg_armament_countermeasure?(armament)
    bonuses.any? ? " <span style='color:#fde047;'>(#{bonuses.join(', ')})</span>" : ''
  end

  def xwsg_stat_cell(label, value, value_color = '#e2e8f0')
    "<div>• <b>#{label}:</b> <span style='color:#{value_color};'>#{value}</span></div>"
  end

  def xwsg_unit_role_function(u_type)
    case u_type
    when 'CapitalShip', 'LightTransport', 'HeavyTransport'
      'Abordagem / Captura de Fábricas'
    when 'Facility'
      'Produção / Treinamento de Unidades'
    when 'Outpost'
      'Defesa / Guarnição Planetária'
    when 'Recon'
      'Reconhecimento / Vigilância de Setor'
    end
  end

  def xwsg_custom_unit_description(fleet)
    raw_desc = if fleet.is_a?(Result)
                 fleet.try(:fleet)&.description
               else
                 fleet.try(:description)
               end

    return nil if raw_desc.blank? || raw_desc.to_s.include?('<')

    raw_desc.to_s
  end

  def xwsg_unit_type_for(fleet)
    if fleet.respond_to?(:type) && fleet.type.present?
      fleet.type
    else
      fleet.try(:unit)&.type
    end
  end

  def xwsg_format_unit_label(fleet)
    unit_name = fleet.try(:name) || fleet.try(:unit)&.name || ''
    if xwsg_non_groupable?(fleet)
      custom_desc = xwsg_custom_unit_description(fleet)
      if custom_desc.present?
        unit_title = custom_desc[/\A\s*([^\s.]+)/, 1]
        return "#{unit_name} '#{unit_title}'" if unit_title.present?
      end
      unit_name.dup
    else
      "#{fleet.try(:quantity)} #{unit_name}"
    end
  end

  def xwsg_non_groupable?(fleet)
    unit = fleet.try(:unit)
    if unit && unit.respond_to?(:groupable?)
      !unit.groupable?
    elsif fleet.respond_to?(:groupable?)
      !fleet.groupable?
    else
      %w[CapitalShip Facility Outpost Warrior].include?(xwsg_unit_type_for(fleet))
    end
  end

  def xwsg_unit_category_label(type)
    {
      'CapitalShip'    => 'NAVE CAPITAL',
      'Facility'       => 'INSTALAÇÃO',
      'Outpost'        => 'POSTO AVANÇADO',
      'DefenseSystem'  => 'DEFESA PLANETÁRIA',
      'Warrior'        => 'GUERREIRO',
      'LightTransport' => 'TRANSPORTE LEVE',
      'HeavyTransport' => 'TRANSPORTE PESADO',
      'Interceptor'    => 'INTERCEPTADOR',
      'Fighter'        => 'CAÇA',
      'Bomber'         => 'BOMBARDEIRO',
      'Recon'          => 'RECONHECIMENTO',
      'Infantry'       => 'INFANTARIA',
      'Cavalry'        => 'CAVALARIA',
      'Artillery'      => 'ARTILHARIA',
      'Armor'          => 'BLINDADO',
      'Trooper'        => 'TROPA',
      'GroundArmy'     => 'TROPA TERRESTRE',
      'Armament'       => 'ARMAMENTO',
      'Upgrade'        => 'MELHORIA'
    }[type] || type.to_s.upcase
  end

  def xwsg_hull_status_color(current, max)
    return '#4ade80' if max <= 0

    ratio = current.to_f / max
    if ratio > 0.6
      '#4ade80'
    elsif ratio > 0.3
      '#fbbf24'
    else
      '#f87171'
    end
  end

  def xwsg_render_integrity_bar(label, current, max, bar_color)
    pct = max > 0 ? [[(current.to_f / max * 100).round, 0].max, 100].min : 0
    "<div style='margin-bottom: 3px;'>" \
      "<div style='display: flex; justify-content: space-between; font-size: 10px; margin-bottom: 2px;'>" \
        "<span style='color: #cbd5e1; font-weight: 700; letter-spacing: 0.4px;'>#{label}</span>" \
        "<span style='color: #{bar_color}; font-family: monospace; font-weight: 700;'>#{current} / #{max}</span>" \
      "</div>" \
      "<div style='width: 100%; height: 4px; background: rgba(30,41,59,0.95); border-radius: 2px; overflow: hidden;'>" \
        "<div style='width: #{pct}%; height: 100%; background: #{bar_color};'></div>" \
      "</div>" \
    "</div>"
  end
end