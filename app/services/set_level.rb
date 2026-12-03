class SetLevel
  def initialize(fleet, result = nil)
    @fleet = fleet
    @result = result
    @setup = Setup.current
    @squad = @fleet&.squad
  end

  def upgrade(points = 1)
    return false if @fleet.nil?

    @fleet.update(level: @fleet.level.to_i + points.to_i)
  end

  # TODO: Calcular ganho de XP/level com base nos resultados da batalha (@result)
  def apply_combat_experience!
    return false if @fleet.nil? || @result.nil?

    upgrade(1)
  end
end