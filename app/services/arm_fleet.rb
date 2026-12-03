class ArmFleet
  def initialize(fleet, quantity, armament = nil)
    @fleet = fleet
    @squad = fleet&.squad
    @quantity = [[quantity.to_i, 0].max, fleet&.quantity.to_i].min
    @armament = armament
  end

  def arm!
    return false unless valid?

    total_cost = @armament.credits.to_i * @quantity

    ActiveRecord::Base.transaction do
      return false unless @squad.debit_resources(total_cost)

      if @quantity == @fleet.quantity
        @fleet.update!(armament: @armament)
      else
        arming_fleet = @fleet.dup
        arming_fleet.update!(quantity: @quantity, armament: @armament)
        @fleet.update!(quantity: @fleet.quantity - @quantity)
      end
    end

    true
  rescue ActiveRecord::RecordInvalid
    false
  end

  def disarm!
    return false if @fleet.nil? || @fleet.armament.nil? || @fleet.blocked? || @fleet.in_production?

    @fleet.update(armament: nil)
  end

  def valid?
    return false if @fleet.nil? || @squad.nil? || @armament.nil?
    return false unless @armament.type == 'Armament'
    return false unless @fleet.armable?
    return false if @quantity <= 0

    (@armament.credits.to_i * @quantity) <= @squad.credits.to_i
  end
end