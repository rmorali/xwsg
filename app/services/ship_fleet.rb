class ShipFleet
  def initialize(quantity, cargo, carrier)
    @quantity = quantity.to_i
    @cargo = cargo
    @carrier = carrier
  end

  def embark!
    return nil if @cargo.nil? || @carrier.nil? || @quantity < 1

    unit_weight = @cargo.unit&.weight.to_i
    @quantity = [@quantity, @cargo.quantity.to_i].min

    if unit_weight > 0
      requested_weight = unit_weight * @quantity
      if requested_weight > @carrier.available_capacity
        @quantity = (@carrier.available_capacity / unit_weight).floor
      end
    end

    return nil if @quantity < 1

    if @cargo.quantity == @quantity
      @cargo.update(carrier: @carrier, destination: @carrier.destination, arrives_in: @carrier.arrives_in)
    else
      left_behind = @cargo.dup
      left_behind.quantity = @cargo.quantity - @quantity
      left_behind.save
      @cargo.update(quantity: @quantity, carrier: @carrier, destination: @carrier.destination, arrives_in: @carrier.arrives_in)
    end
  end

  def disembark!
    return nil if @cargo.nil? || @carrier.nil? || @quantity < 1
    return nil unless @cargo.carrier_id == @carrier.id

    @quantity = [@quantity, @cargo.quantity.to_i].min

    if @cargo.quantity == @quantity
      @cargo.update(carrier: nil, destination: nil, arrives_in: nil)
    else
      left_inside = @cargo.dup
      left_inside.quantity = @cargo.quantity - @quantity
      left_inside.save
      @cargo.update(quantity: @quantity, carrier: nil, destination: nil, arrives_in: nil)
    end
  end
end