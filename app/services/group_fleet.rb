class GroupFleet
  def initialize(planet)
    @planet = planet
  end

  def group!
    Fleet.transaction do
      groups.each do |duplicates|
        valid_duplicates = duplicates.reject { |f| f.destroyed? || f.quantity.to_i <= 0 }
        first_one = valid_duplicates.shift
        next unless first_one&.groupable

        valid_duplicates.each do |double|
          next if double.id == first_one.id

          migrate_dependencies!(from: double, to: first_one)
          first_one.increment!(:quantity, double.quantity.to_i)
          double.destroy!
        end
      end
    end

    @planet.fleets.reset
  end

  private

  def groups
    @planet.fleets.reload.reorder(id: :asc).group_by do |fleet|
      fleet_attributes(fleet)
    end.values
  end

  def migrate_dependencies!(from:, to:)
    Fleet.where(carrier_id: from.id).update_all(carrier_id: to.id)
    Result.where(fleet_id: from.id).update_all(fleet_id: to.id)
  end

  def fleet_attributes(fleet)
    [
      fleet.unit_id,
      fleet.planet_id,
      fleet.squad_id,
      fleet.round_id,
      fleet.moving?,
      fleet.destination_id,
      fleet.arrives_in,
      fleet.carrier_id,
      fleet.ready_in.to_i,
      fleet.armament_id,
      fleet.blocked?
    ]
  end
end