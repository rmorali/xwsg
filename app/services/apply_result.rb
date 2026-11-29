class ApplyResult
  def initialize(result)
    @result = result
    @fleet = @result.fleet
  end

  def apply!
    @result.allow_ai_resolution = true
    remaining = [@result.quantity.to_i - @result.blasted.to_i - @result.fled.to_i - @result.captured.to_i, 0].max
    @result.update!(final_quantity: remaining)

    return unless @fleet

    sync_integrity!
    sync_blocked!
    blast! if @result.blasted.to_i > 0
    flee! if @result.fled.to_i > 0
    capture! if @result.captured.to_i > 0 && @result.captor
  end

  def sync_integrity!
    return unless non_groupable?

    attrs = {}
    attrs[:shield] = @result.shield unless @result.shield.nil?
    attrs[:hull]   = @result.hull unless @result.hull.nil?
    @fleet.update(attrs) if attrs.any?
  end

  def sync_blocked!
    return if @result.blocked.nil?

    @fleet.update(blocked: @result.blocked)
  end

  def blast!
    unload_carrier if @result.blasted.to_i >= @fleet.quantity.to_i
    @fleet.update(quantity: [@fleet.quantity.to_i - @result.blasted.to_i, 0].max)
  end

  def flee!
    unload_carrier
    if @result.movable?
      routes = Route.in_range_for(@fleet)
      destination_planet = routes[rand(routes.count)]
      best_routes = routes.select { |planet| planet.fleets.any? { |fleet| fleet.squad == @fleet.squad } && !planet.under_attack? }
      destination_planet = best_routes[rand(best_routes.count)] if best_routes.count > 0
    else
      destination_planet = @result.planet
    end
    fleeing_fleet = @fleet.dup
    fleeing_fleet.update(quantity: @result.fled, planet: destination_planet)
    @fleet.update(quantity: [@fleet.quantity.to_i - @result.fled.to_i, 0].max)
  end

  def capture!
    unload_carrier
    captured_fleet = @fleet.dup
    captured_fleet.update(
      quantity: @result.captured,
      squad: @result.captor,
      ready_in: 2,
      blocked: @result.blocked.nil? ? true : @result.blocked
    )
    @fleet.update(quantity: [@fleet.quantity.to_i - @result.captured.to_i, 0].max)
  end

  def unload_carrier
    cargo = @fleet.cargo
    cargo.update_all(carrier_id: nil)
  end

  private

  def non_groupable?
    unit = @result.unit || @fleet&.unit
    return false unless unit

    !unit.groupable?
  end
end