class CreateResult
  def initialize
  end

  def create!
    round = Round.current
    planets = Planet.select { |p| p.under_attack? }

    planets.each do |p|
      description = attack_distance
      description << attack_order
      created_by_fleet_id = {}
      active_fleets = p.fleets.reload.alive.to_a

      active_fleets.each do |f|
        if f.blocked?
          f.update_column(:blocked, false)
          f.blocked = false
        end

        unless f.in_production?
          f.update(level: f.level.to_i + 1)
        end

        current_shield = f.shield.nil? ? f.unit&.shield : f.shield
        current_hull   = f.hull.nil? ? f.unit&.hull : f.hull

        result = Result.create(
          round: round,
          unit: f.unit,
          fleet: f,
          squad: f.squad,
          planet: f.planet,
          quantity: f.quantity,
          destination: f.destination,
          level: f.level,
          arrives_in: f.arrives_in,
          ready_in: f.ready_in,
          description: description,
          armament: f.armament,
          shield: current_shield,
          hull: current_hull,
          blocked: false
        )

        created_by_fleet_id[f.id] = result
      end

      # Vincula os carriers após todos os Results do planeta terem sido criados
      active_fleets.each do |f|
        next unless f.carrier_id.present?

        result = created_by_fleet_id[f.id]
        carrier_result = created_by_fleet_id[f.carrier_id] || Result.where(round: round, fleet_id: f.carrier_id).last
        result&.update_column(:carrier_id, carrier_result.id) if carrier_result
      end
    end
  end

  def attack_order
    ""
    # params = "Iniciativa de ataque:<br>"
    # order = Squad.all.sample(Squad.count)
    # i = 1
    # order.each do |o|
    #   params << "<span style='color: #{o.color}; font-weight: bold'>"
    #   params << "#{i}.º #{o.name}<br>"
    #   params << "</span>"
    #   i += 1
    # end
    # params
  end

  def attack_distance
    distance = rand(3..7)
    params = "Distancia de ataque:<br>"
    params << "<span style='font-weight: bold; font-size: 12px'> #{distance}km </span><br><br>"
    params
  end
end