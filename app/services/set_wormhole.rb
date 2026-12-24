class SetWormhole
  def initialize
    @setup = Setup.current
  end

  def create!(excluded_planet_ids: [])
    Route.where(wormhole: true).destroy_all

    excluded_ids = Array(excluded_planet_ids).map(&:to_i).to_set
    planets = Planet.all.reject { |planet| excluded_ids.include?(planet.id) }

    existing_pairs = Route.all.each_with_object(Set.new) do |route, pairs|
      a_id = route[:vector_a]
      b_id = route[:vector_b]
      next unless a_id && b_id

      pairs.add([a_id, b_id].sort)
    end

    used_planet_ids = Set.new
    created = 0
    target = @setup&.initial_wormholes.to_i

    planets.combination(2).to_a.shuffle.each do |planet_a, planet_b|
      break if created >= target
      next if used_planet_ids.include?(planet_a.id) || used_planet_ids.include?(planet_b.id)
      next if existing_pairs.include?([planet_a.id, planet_b.id].sort)

      route = Route.create(vector_a: planet_a, vector_b: planet_b, distance: 2, wormhole: true)
      next unless route.persisted?

      used_planet_ids.add(planet_a.id)
      used_planet_ids.add(planet_b.id)
      created += 1
    end
  end
end