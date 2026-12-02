class ApplyResult
  attr_reader :captured_fleet_ids

  def initialize(result)
    @result = result
    @fleet = @result.fleet
    @captured_fleet_ids = []
  end

  def apply!
    @result.allow_ai_resolution = true
    effective_fled = @result.movable? ? @result.fled.to_i : 0
    remaining = [@result.quantity.to_i - @result.blasted.to_i - effective_fled - @result.captured.to_i, 0].max
    @result.update!(fled: effective_fled, final_quantity: remaining)

    return unless @fleet

    sync_integrity!
    sync_blocked!
    blast! if @result.blasted.to_i > 0
    flee! if effective_fled > 0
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
    if @result.blasted.to_i >= @fleet.quantity.to_i
      in_production_cargo, ready_cargo = @fleet.cargo.to_a.partition { |c| fleet_in_production?(c) }
      in_production_cargo.each do |cargo_fleet|
        cargo_fleet.update!(quantity: 0, carrier_id: nil)
      end
      ready_cargo.each do |cargo_fleet|
        cargo_fleet.update!(carrier_id: nil)
      end
    end

    @fleet.update(quantity: [@fleet.quantity.to_i - @result.blasted.to_i, 0].max)
  end

  def flee!
    return unless @result.movable?

    unload_carrier
    fled_qty = [@result.fled.to_i, @fleet.quantity.to_i].min
    return if fled_qty <= 0

    routes = Route.in_range_for(@fleet)
    return if routes.empty?

    destination_planet = routes[rand(routes.count)]
    best_routes = routes.select do |planet|
      planet.fleets.any? { |fleet| fleet.squad == @fleet.squad } && !planet.under_attack?
    end
    destination_planet = best_routes[rand(best_routes.count)] if best_routes.count > 0

    remaining_qty = [@fleet.quantity.to_i - fled_qty, 0].max

    if remaining_qty.zero?
      @fleet.update!(
        planet: destination_planet,
        carrier_id: nil,
        destination_id: nil
      )
    else
      @fleet.update!(quantity: remaining_qty)
      fleeing_fleet = @fleet.dup
      fleeing_fleet.update!(
        quantity: fled_qty,
        planet: destination_planet,
        carrier_id: nil,
        destination_id: nil
      )
    end
  end

  def capture!
    captured_qty = [@result.captured.to_i, @fleet.quantity.to_i].min
    return if captured_qty <= 0 || @result.captor.nil?

    in_production_cargo, ready_cargo = @fleet.cargo.to_a.partition { |c| fleet_in_production?(c) }
    ready_cargo.each { |c| c.update!(carrier_id: nil) }

    remaining_qty = [@fleet.quantity.to_i - captured_qty, 0].max

    if remaining_qty.zero?
      @fleet.update!(
        squad: @result.captor,
        ready_in: nil,
        blocked: true,
        carrier_id: nil,
        destination_id: nil
      )
      target_carrier = @fleet
    else
      @fleet.update!(quantity: remaining_qty)
      target_carrier = @fleet.dup
      target_carrier.update!(
        quantity: captured_qty,
        squad: @result.captor,
        ready_in: nil,
        blocked: true,
        carrier_id: nil,
        destination_id: nil
      )
    end

    @captured_fleet_ids << target_carrier.id

    in_production_cargo.each do |cargo_fleet|
      cargo_fleet.update!(
        squad: @result.captor,
        blocked: true,
        carrier_id: target_carrier.id,
        destination_id: nil
      )
      @captured_fleet_ids << cargo_fleet.id
    end
  end

  def unload_carrier
    cargo = @fleet.cargo
    cargo.update_all(carrier_id: nil)
  end

  private

  def fleet_in_production?(fleet)
    if fleet.respond_to?(:in_production?)
      fleet.in_production?
    else
      fleet.ready_in.to_i > 0
    end
  end

  def non_groupable?
    unit = @result.unit || @fleet&.unit
    return false unless unit

    !unit.groupable?
  end
end