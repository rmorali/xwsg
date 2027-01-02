class Fleet < ApplicationRecord
  CANCELABLE_TYPES = %w[Facility CapitalShip Warrior Outpost].freeze

  default_scope { order(squad_id: :ASC, unit_id: :ASC) }
  scope :terrain, ->(terrain) { joins(:unit).where('terrain = ?', terrain) }
  scope :enemy_of, ->(squad) { where('squad_id != ?', squad) }
  scope :alive, -> { where('quantity > 0') }

  belongs_to :unit
  belongs_to :squad
  belongs_to :planet
  belongs_to :round
  belongs_to :carrier, class_name: 'Fleet', foreign_key: 'carrier_id', optional: true
  belongs_to :destination, class_name: 'Planet', foreign_key: 'destination_id', optional: true
  belongs_to :armament, class_name: 'Unit', foreign_key: 'armament_id', optional: true
  has_many :results

  delegate :name, :credits, :type, :influence_ratio, :facility?, :outpost?, :image,
           :hyperdrive, :groupable, :carriable, :armable, :armory, :producing_time,
           :free_jump, :free_jump?, :can_hyperspace?, :restricted_to_friendly_planets?, to: :unit

  validate :unique_warrior_per_squad, on: :create

  after_save :destroy_if_empty

  def armory?
    armory
  end

  def armable?
    armable == true && armament.nil? && !blocked? && !in_production?
  end

  def upgradable?
    return false
    # level < 3 && type == 'CapitalShip' && !blocked?
  end

  def describable?
    !groupable
  end

  def radar?
    return false
    # level >= 3 && type == 'CapitalShip' && !blocked?
  end

  RADAR_VISIBLE_TYPES = %w[Facility CapitalShip Outpost Infantry Artillery Warrior].freeze

  def visible_by_radar?
    RADAR_VISIBLE_TYPES.include?(type)
  end

  def loadable?
    true if capacity.to_i > 0
  end

  def builder?
    return false if moving? || in_production? || blocked?

    @setup = Setup.current
    return true if type == 'Facility'
    return true if type == @setup.builder_unit && quantity >= @setup.minimum_fleet_for_build

    false
  end

  def moving?
    true if destination
  end

  def movable?
    return false if in_production? || blocked? || !carrier.nil?
    return false unless can_hyperspace?

    Route.in_range_for(self).any?
  end

  def in_production?
    ready_in.to_i > 0
  end

  def cancelable?
    in_production? && CANCELABLE_TYPES.include?(type) && !blocked?
  end

  def cancellation_refund
    return 0 unless cancelable?

    total_time = producing_time.to_i
    return 0 if total_time <= 0

    total_cost = squad ? squad.effective_unit_cost(unit, quantity) : (credits.to_i * quantity.to_i)
    ratio = [ready_in.to_f / total_time, 1.0].min
    (total_cost * ratio).ceil
  end

  def production_status
    100 / (ready_in + 1)
  end

  def cargo
    Fleet.where(carrier: self)
  end

  def capacity
    quantity * unit.capacity
  end

  def available_capacity
    return 0 if in_production?
    loaded = 0
    cargo.each { |cargo| loaded += cargo.weight }
    capacity - loaded
  end

  def used_capacity
    capacity - available_capacity
  end

  def weight
    quantity * unit.weight
  end

  def carriables
    fleets = Fleet.where(planet: planet, squad: squad, destination: nil, carrier: nil)
    lighter = fleets.select do |fleet|
      fleet.carriable &&
        !fleet.in_production? &&
        !fleet.blocked? &&
        fleet.unit.weight <= available_capacity
    end
    lighter.reject { |fleet| fleet == self }
  end

  def influence
    return 0 if moving? || in_production? || blocked?

    quantity * credits * influence_ratio
  end

  def destroy_if_empty
    destroy if quantity.to_i <= 0
  end

  private

  def unique_warrior_per_squad
    return unless unit&.type == 'Warrior' && squad_id.present?

    if quantity.to_i > 1
      errors.add(:quantity, 'cannot exceed 1 for Warrior units')
    end

    if Fleet.alive.exists?(squad_id: squad_id, unit_id: unit_id)
      errors.add(:unit, 'already active in this squad')
    end
  end
end