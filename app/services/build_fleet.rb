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
      break unless valid?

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
        raise ActiveRecord::Rollback unless @squad.debit_resources(@unit.credits.to_i)

        built_any = fleet.persisted?
      end
    rescue ActiveRecord::RecordInvalid
      break
    end

    built_any
  end

  def valid?
    return false if @unit.nil? || @squad.nil? || @planet.nil?

    @unit.credits.to_i <= @squad.credits.to_i
  end
end