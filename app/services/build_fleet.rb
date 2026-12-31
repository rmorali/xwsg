class BuildFleet
  def initialize(quantity, unit, squad, planet, facility = nil)
    @quantity = quantity.to_i
    @unit = unit
    @planet = planet
    @squad = squad
    @facility = @unit&.producing_time.to_i > 0 ? facility : nil
    @round = Round.current
  end

  def build!
    return false if @quantity <= 0 || !valid?

    built_any = false

    @quantity.times do
      cost = current_unit_cost
      break unless valid?(cost)

      ActiveRecord::Base.transaction do
        fleet = Fleet.create!(
          quantity: 1,
          unit: @unit,
          squad: @squad,
          planet: @planet,
          round: @round,
          ready_in: @unit.producing_time.to_i,
          carrier: @facility,
          level: 0,
          ai: @squad.ai
        )
        raise ActiveRecord::Rollback unless @squad.debit_resources(cost)

        built_any = fleet.persisted?
      end
    rescue ActiveRecord::RecordInvalid
      break
    end

    built_any
  end

  def valid?(cost = current_unit_cost)
    return false if @unit.nil? || @squad.nil? || @planet.nil?

    cost <= @squad.credits.to_i
  end

  private

  def current_unit_cost
    return 0 if @unit.nil? || @squad.nil?

    @squad.effective_unit_cost(@unit, 1)
  end
end