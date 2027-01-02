class Planet < ApplicationRecord
  scope :seen_by, ->(squad) { joins(:fleets).where(fleets: { squad: squad }).group("planets.id") }
  scope :fog_seen_by, ->(squad) {
    recent_ids = recent_fog_round_ids
    return none if recent_ids.empty?

    joins(:results)
      .where(results: { squad: squad, round_id: recent_ids })
      .group("planets.id")
  }

  serialize :domination, type: Hash, coder: YAML
  has_many :fleets
  has_many :results

  def self.recent_fog_round_ids
    current_round = Round.current
    return [] unless current_round

    Round.where('id < ?', current_round.id).order(id: :desc).limit(4).pluck(:id)
  end

  def income
    @setup ||= Setup.current
    credits * @setup.planet_income_ratio
  end

  def image
    "planets/#{name.downcase}.png"
  end

  def under_attack?
    if fleets.loaded?
      fleets.map(&:squad_id).compact.uniq.size > 1
    else
      true if fleets.distinct.count('squad_id') > 1
    end
  end

  def fog_seen_by(squad)
    round = Round.current
    return [] unless round&.strategy?

    recent_ids = self.class.recent_fog_round_ids
    return [] if recent_ids.empty?

    my_last_round_id = results.where(squad: squad, round_id: recent_ids).maximum(:round_id)
    return [] unless my_last_round_id

    fog = []
    results.where(round_id: my_last_round_id)
           .includes(:squad, :unit)
           .sort_by { |a| [a.squad.name, a.unit.id, a.quantity.to_i] }
           .each do |result|
      fog << result if result.squad != squad && !result.captor
      fog << result if result.squad == squad && result.captor
    end
    fog
  end

  def fleets_seen_by(squad)
    round = Round.current
    seen_fleets = []
    seen_fleets = fleets.sort_by { |a| [a.squad.name, a.unit.id, a.quantity] } if fleets.any? { |f| f.squad == squad }
    seen_fleets.reject! { |fleet| fleet.squad != squad } if round.strategy?
    seen_fleets
    #TODO: Show enemy fleets produced before current round if squad has a radar
  end

  def fleets_seen_by_radar(squad)
    round = Round.current
    seen_fleets = []
    Route.in_range_for(self).each do |route|
      if route.fleets.any? { |u| u.radar? && u.squad == squad}
        seen_fleets = fleets.sort_by { |a| [a.squad.name, a.unit.id, a.quantity] }
        seen_fleets.reject! { |fleet| fleet.squad == squad || !fleet.visible_by_radar? || fleet.round == round }
      end
    end
    seen_fleets
  end

  def wormholes_seen_by_radar(squad)
    seen_wormholes = nil
    Route.in_range_for(self).each do |route|
      if route.fleets.any? { |u| u.radar? && u.squad == squad}
        seen_wormholes = true
      end
    end
    seen_wormholes
  end

  def fleets_influence
    fleets.group_by(&:squad).map do |squad, squad_fleets|
      [squad, squad_fleets.sum(&:influence)]
    end
  end

  def squads
    squads = []
    fleets.each do |f|
      squads << f.squad
    end
    squads.uniq
  end

  def self.random
    planets = Planet.all.select { |p| p.fleets.empty? }
    planet = planets[rand(planets.count)]
    planet
  end

  def wormhole?
    true if routes.any? { |route| route.wormhole? }
  end

  def wormhole_to
    params = "Wormhole para: "
    wormhole = routes.last
    if wormhole.vector_a == self
      params << wormhole.vector_b.name
    else
      params << wormhole.vector_a.name
    end
    params
  end

  def routes
    Route.where('vector_a == ? OR vector_b == ?', self, self).uniq
  end

  def results
    Result.where(planet: self)
  end
end