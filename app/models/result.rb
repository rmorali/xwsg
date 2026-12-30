class Result < ApplicationRecord
  default_scope { order(round_id: :ASC, squad_id: :ASC, unit_id: :ASC) }
  belongs_to :round
  belongs_to :unit
  belongs_to :fleet
  belongs_to :squad
  belongs_to :planet
  belongs_to :captor, class_name: 'Squad', foreign_key: 'captor_id', optional: true
  belongs_to :carrier, class_name: 'Result', foreign_key: 'carrier_id', optional: true
  belongs_to :destination, class_name: 'Planet', foreign_key: 'destination_id', optional: true
  belongs_to :armament, class_name: 'Unit', foreign_key: 'armament_id', optional: true

  delegate :name, :credits, :type, :influence_ratio, :facility?, :image,
           :hyperdrive, :groupable, :groupable?, :carriable, :armable, :armory, :producing_time,
           :free_jump, :free_jump?, :can_hyperspace?, :restricted_to_friendly_planets?, to: :unit

  before_validation :sanitize_unmovable_flee

  validates_numericality_of :blasted, :fled, :captured, :shield, :hull, allow_blank: true
  validate :captor_if_captured
  validate :posted_results
  validate :movable_if_fled
  validate :round_must_be_active, on: :update

  def armory?
    armory
  end

  def can_flee_with_carrier?
    carrier_id.present?
  end

  def movable?
    return false unless fleet
    return false if blocked? || in_production?
    return false unless can_hyperspace?

    Route.in_range_for(fleet).any?
  end

  def moving?
    destination.present?
  end

  def in_production?
    ready_in.to_i > 0
  end

  def production_status
    100.to_f / (ready_in + 1).to_f
  end

  def builder?
    @setup = Setup.current
    ability = nil
    ability = true if type == 'Facility'
    ability = true if type == @setup.builder_unit && quantity >= @setup.minimum_fleet_for_build
    ability = false if moving? || in_production?
    ability
  end

  def radar?
    level >= 3 && type == 'CapitalShip'
  end

  def cargo
    Result.where(carrier: self)
  end

  def capacity
    quantity * unit.capacity
  end

  def available_capacity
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

  def influence
    fleet_influence = 0
    fleet_influence = quantity * credits * influence_ratio unless moving? || in_production?
    fleet_influence
  end

  def captor_if_captured
    return errors.add :captor, :empty if captured.to_i > 0 && !captor
    true
  end

  def posted_results
    posted = blasted.to_i + fled.to_i + captured.to_i
    return errors.add :blasted, 'exceed fleet quantity' if posted > quantity.to_i || posted < 0
    true
  end

  def movable_if_fled
    return errors.add(:fled, 'unit cannot flee without hyperdrive or valid routes') if fled.to_i > 0 && !movable? && !can_flee_with_carrier?

    true
  end

  def round_must_be_active
    return if allow_ai_resolution

    current_round = Round.current
    manual_allowed = Setup.current.nil? || Setup.current.manual_combats_enabled?

    if round == current_round && current_round&.space_combat? && !current_round.combat_simulated? && manual_allowed
      return
    end

    errors.add(:round, 'is closed or already simulated and cannot be modified')
  end

  attr_accessor :allow_ai_resolution

  private

  def sanitize_unmovable_flee
    return unless allow_ai_resolution
    return if fled.to_i <= 0 || movable? || can_flee_with_carrier?

    self.fled = 0
  end
end