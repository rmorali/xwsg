class UpdateFleet
  def move!
    Fleet.where.not(destination: nil).where('arrives_in > 0').find_each do |fleet|
      fleet.update(arrives_in: fleet.arrives_in.to_i - 1)
    end

    Fleet.where.not(destination: nil).where('arrives_in <= 0').find_each do |fleet|
      fleet.update(planet: fleet.destination, destination: nil, arrives_in: nil)
    end
  end

  def build!
    Fleet.where('ready_in > 0').find_each do |fleet|
      fleet.update(ready_in: fleet.ready_in.to_i - 1)
    end

    Fleet.where('ready_in <= 0').find_each do |fleet|
      fleet.update(ready_in: nil)
    end
  end
end