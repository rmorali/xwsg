class ApplyResult
  attr_reader :captured_fleet_ids, :blocked_fleet_ids

  def initialize(result)
    @result = result
    @fleet = @result.fleet
    @captured_fleet_ids = []
    @blocked_fleet_ids = []
  end

  def apply!
    @result.allow_ai_resolution = true
    can_flee = @result.movable? || @result.carrier_id.present?
    effective_fled = can_flee ? @result.fled.to_i : 0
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
    @blocked_fleet_ids << @fleet.id if @result.blocked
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

    fled_qty = [@result.fled.to_i, @fleet.quantity.to_i].min
    return if fled_qty <= 0

    routes = Route.in_range_for(@fleet)
    return if routes.empty?

    requested_planet = @result.destination
    destination_planet = if requested_planet && routes.any? { |p| p.id == requested_planet.id }
                           requested_planet
                         else
                           best_routes = routes.select do |planet|
                             planet.fleets.any? { |fleet| fleet.squad == @fleet.squad } && !planet.under_attack?
                           end
                           best_routes.any? ? best_routes[rand(best_routes.count)] : routes[rand(routes.count)]
                         end

    original_qty = [@fleet.quantity.to_i, 1].max
    remaining_qty = [@fleet.quantity.to_i - fled_qty, 0].max
    flee_ratio = fled_qty.to_f / original_qty

    if remaining_qty.zero?
      @fleet.update!(
        planet: destination_planet,
        carrier_id: nil,
        destination_id: nil
      )
      move_cargo_with_fleeing_carrier!(@fleet, destination_planet, flee_ratio: 1.0)
    else
      @fleet.update!(quantity: remaining_qty)
      fleeing_fleet = @fleet.dup
      fleeing_fleet.update!(
        quantity: fled_qty,
        planet: destination_planet,
        carrier_id: nil,
        destination_id: nil
      )
      move_cargo_with_fleeing_carrier!(fleeing_fleet, destination_planet, flee_ratio: flee_ratio)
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

  def move_cargo_with_fleeing_carrier!(destination_carrier, destination_planet, flee_ratio:)
    @fleet.cargo.to_a.each do |cargo_fleet|
      # Unidades Space são desembarcadas obrigatoriamente e não acompanham o carrier no salto
      if cargo_fleet.unit&.terrain.to_s.casecmp('Space').zero?
        cargo_fleet.update!(carrier_id: nil)
        next
      end

      cargo_qty = cargo_fleet.quantity.to_i
      next if cargo_qty <= 0

      if flee_ratio >= 1.0
        cargo_fleet.update!(
          planet: destination_planet,
          carrier_id: destination_carrier.id,
          destination_id: nil
        )
      else
        move_qty = (cargo_qty * flee_ratio).ceil.clamp(0, cargo_qty)
        next if move_qty <= 0

        left_qty = [cargo_qty - move_qty, 0].max
        if left_qty.zero?
          cargo_fleet.update!(
            planet: destination_planet,
            carrier_id: destination_carrier.id,
            destination_id: nil
          )
        else
          cargo_fleet.update!(quantity: left_qty)
          fleeing_cargo = cargo_fleet.dup
          fleeing_cargo.update!(
            quantity: move_qty,
            planet: destination_planet,
            carrier_id: destination_carrier.id,
            destination_id: nil
          )
        end
      end
    end
  end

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