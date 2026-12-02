class MoveFleet
  def initialize(fleet, quantity, destination)
    @fleet = fleet
    @quantity = quantity
    @destination = destination
    @round = Round.current
    return nil unless @fleet
  end

  def order!
    if @quantity.zero? || @destination.nil?
      cancel!
      return nil
    end

    return nil unless @fleet.movable?
    return nil unless Route.in_range_for(@fleet).include?(@destination)

    if @quantity < @fleet.quantity
      left_behind = @fleet.dup
      left_behind.quantity = @fleet.quantity - @quantity
      left_behind.save
      @fleet.cargo.each { |cargo| cargo.update(carrier: nil) }
      @fleet.update(quantity: @quantity)
    end
    @fleet.update(destination: @destination, arrives_in: arrives_in)
    @fleet.cargo.each { |cargo| cargo.update(destination: @destination, arrives_in: arrives_in) }
  end

  def cancel!
    return nil if @fleet.blocked?

    @fleet.update(destination: nil, arrives_in: nil)
    @fleet.cargo.each { |cargo| cargo.update(destination: nil, arrives_in: nil) }
    nil
  end

  def arrives_in
    1
  end
end