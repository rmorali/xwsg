class Route < ApplicationRecord
  belongs_to :vector_a, class_name: 'Planet', foreign_key: 'vector_a'
  belongs_to :vector_b, class_name: 'Planet', foreign_key: 'vector_b'

  def self.edges
    Route.includes(:vector_a, :vector_b).flat_map do |r|
      next [] unless r.vector_a && r.vector_b

      [[r.vector_a, r.vector_b, r.distance], [r.vector_b, r.vector_a, r.distance]]
    end
  end

  def self.path(origin, destination)
    shortest_path_and_cost(origin, destination).first
  end

  def self.cost(origin, destination)
    shortest_path_and_cost(origin, destination).last
  end

  def self.shortest_path_and_cost(origin, destination)
    return [[], 0] if origin.nil? || destination.nil?
    return [[origin], 0] if origin.id == destination.id

    adjacency = Hash.new { |h, k| h[k] = [] }
    nodes_by_id = { origin.id => origin, destination.id => destination }

    Route.includes(:vector_a, :vector_b).each do |route|
      a = route.vector_a
      b = route.vector_b
      next unless a && b

      weight = route.distance.to_i
      nodes_by_id[a.id] = a
      nodes_by_id[b.id] = b
      adjacency[a.id] << [b.id, weight]
      adjacency[b.id] << [a.id, weight]
    end

    distances = { origin.id => 0 }
    previous = {}
    unvisited = nodes_by_id.keys

    until unvisited.empty?
      current_id = unvisited.min_by { |id| distances.fetch(id, Float::INFINITY) }
      break if current_id.nil? || distances[current_id].nil?
      break if current_id == destination.id

      unvisited.delete(current_id)

      adjacency[current_id].each do |neighbor_id, weight|
        next unless unvisited.include?(neighbor_id)

        alt = distances[current_id] + weight
        if alt < distances.fetch(neighbor_id, Float::INFINITY)
          distances[neighbor_id] = alt
          previous[neighbor_id] = current_id
        end
      end
    end

    return [[], nil] unless distances.key?(destination.id)

    path_ids = []
    curr = destination.id
    while curr
      path_ids.unshift(curr)
      curr = previous[curr]
    end

    [path_ids.map { |id| nodes_by_id[id] }, distances[destination.id]]
  end

  def self.in_range_for(fleet = nil)
    return [] unless fleet
    return connected_planets(fleet) if fleet.is_a?(Planet)
    return [] unless fleet.can_hyperspace?

    planets = connected_planets(fleet.planet)
    if fleet.restricted_to_friendly_planets?
      planets.select! { |planet| planet.fleets.any? { |f| f.squad == fleet.squad } }
    end

    planets
  end

  def self.connected_planets(origin_planet)
    return [] unless origin_planet

    Route.where('vector_a = ? OR vector_b = ?', origin_planet, origin_planet)
         .flat_map { |route| [route.vector_a, route.vector_b] }
         .uniq
         .reject { |planet| planet == origin_planet }
  end

  def wormhole?
    wormhole
  end
end