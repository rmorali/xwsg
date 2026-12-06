module PlanetHelper
  def planet_aura_data(planet, squad, visible_fleets, radar_fleets, fog_fleets)
    # 1. Verifica se o próprio esquadrão está presente no planeta
    own_fleet = visible_fleets.find { |f| f.squad == squad } ||
                planet.fleets.find { |f| f.squad == squad }

    # Conflito (anel vermelho em movimento) só aparece se houver unidade do Squad no planeta
    under_attack = planet.under_attack? && own_fleet.present?

    classes = ['has-aura']
    classes << 'is-contested' if under_attack

    # 2. Define a cor da aura: ocupante (próprio, visível, radar ou fog) ou preto padrão
    aura_color = if own_fleet
                   squad.color.presence || '#38bdf8'
                 elsif visible_fleets.any?
                   visible_fleets.first.squad&.color.presence || '#ef4444'
                 elsif radar_fleets.any?
                   radar_fleets.first.squad&.color.presence || '#ef4444'
                 elsif fog_fleets.any?
                   fog_fleets.first.squad&.color.presence || '#ef4444'
                 else
                   'rgba(0, 0, 0, 0.9)'
                 end

    {
      classes: classes.join(' '),
      style: "--planet-aura-color: #{aura_color};",
      under_attack: under_attack
    }
  end
end