class GroupFleet
  def initialize(planet)
    @planet = planet
  end

  def group!
    Fleet.transaction do
      loop do
        merged_any = false

        groups.each do |duplicates|
          valid_duplicates = duplicates.reject { |f| f.destroyed? || f.quantity.to_i <= 0 }
          first_one = valid_duplicates.shift
          next unless first_one&.groupable

          valid_duplicates.each do |double|
            next if double.id == first_one.id

            migrate_dependencies!(from: double, to: first_one)
            latest_round_id = [first_one.round_id, double.round_id].compact.max
            first_one.increment!(:quantity, double.quantity.to_i)
            first_one.update_columns(round_id: latest_round_id) if latest_round_id && first_one.round_id != latest_round_id
            double.destroy!
            merged_any = true
          end
        end

        break unless merged_any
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

    Result.where(fleet_id: from.id).find_each do |result|
      existing = Result.find_by(fleet_id: to.id, round_id: result.round_id)
      if existing
        result.destroy!
      else
        result.update_columns(fleet_id: to.id)
      end
    end
  end

  def fleet_attributes(fleet)
    [
      fleet.unit_id,
      fleet.planet_id,
      fleet.squad_id,
      !!fleet.moving?,
      fleet.destination_id.presence,
      fleet.arrives_in.to_i,
      fleet.carrier_id.presence,
      fleet.ready_in.to_i,
      fleet.armament_id.presence,
      !!fleet.blocked?
    ]
  end
end