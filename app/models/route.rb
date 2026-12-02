class Route < ApplicationRecord
  belongs_to :vector_a, class_name: 'Planet', foreign_key: 'vector_a'
  belongs_to :vector_b, class_name: 'Planet', foreign_key: 'vector_b'

  def self.edges
    edges = []
    Route.all.each do |r|
      edges << [r.vector_a, r.vector_b, r.distance]
      edges << [r.vector_b, r.vector_a, r.distance]
    end
    edges
  end

  def self.path(origin, destination)
    Dijkstra.new(origin, destination, edges).shortest_path
  end

  def self.cost(origin, destination)
    Dijkstra.new(origin, destination, edges).cost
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