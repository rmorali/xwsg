class SetIncome
  def initialize(squad, planet)
    @squad = squad
    @planet = planet
    @setup = Setup.current
  end

  def current
    return 0 if @squad.nil? || @planet.nil?
    return 0 unless @planet.fleets.any? { |f| f.squad == @squad }

    influence_for_domination = @setup&.minimum_fleet_for_dominate.to_i
    return 0 if influence_for_domination <= 0

    squad_influence = 0
    @planet.fleets_influence.each do |fleet_squad, influence|
      squad_influence += influence if fleet_squad == @squad
    end

    squad_influence = [squad_influence, influence_for_domination].min
    squad_ratio = squad_influence.to_f / influence_for_domination
    (squad_ratio * @planet.income.to_i).to_i
  end

  def total
    return 0 if @squad.nil?

    Planet.seen_by(@squad).sum do |planet|
      SetIncome.new(@squad, planet).current
    end
  end

  def net_total
    return 0 if @squad.nil?

    total - @squad.upkeep_cost
  end
end