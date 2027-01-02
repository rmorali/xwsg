class FleetsController < ApplicationController
  before_action :authenticate_user!
  before_action :require_squad!
  respond_to :html, :js

  def edit
    @setup = Setup.current
    @squad = current_squad
    @round = Round.current
    @fleet = @squad.fleets.find(params[:id])
    @planet = @fleet.planet
    @destinations = Route.in_range_for(@fleet)
    @carriables = @fleet.carriables
    @units = available_build_units(@squad, @fleet, @setup)
    @armables = @planet.fleets.select { |fleet| fleet.armable? && fleet.squad == @squad }
    @armaments = Unit.allowed_for(@squad.faction.name).where(type: 'Armament')
    @capital_ship_discount_pct = @squad.capital_ship_discount_pct
  rescue ActiveRecord::RecordNotFound
    respond_to do |format|
      format.js { render js: "$('.modal').modal('hide'); location.reload();" }
      format.html { redirect_to root_path }
    end
  end

  def move
    @fleet = current_squad.fleets.find(params[:id])
    planet = @fleet.planet
    squad = @fleet.squad
    unit_id = @fleet.unit_id

    @fleet.with_lock do
      @fleet.reload
      raw_destination = fleet_params[:destination].to_s

      if raw_destination == '0'
        @destination = nil
        @quantity = 0
      else
        @destination = Planet.find_by(id: raw_destination.to_i)
        @quantity = fleet_params[:quantity].to_i
      end

      MoveFleet.new(@fleet, @quantity, @destination).order!
      GroupFleet.new(planet).group!
      GroupFleet.new(@destination).group! if @destination && @destination != planet
    end

    redirect_to_fleet_edit(@fleet, planet: planet, squad: squad, unit_id: unit_id)
  rescue ActiveRecord::RecordNotFound
    redirect_to root_path
  end

  def embark
    @carrier = current_squad.fleets.find(params[:id])
    planet = @carrier.planet
    squad = @carrier.squad

    @carrier.with_lock do
      @carrier.reload
      @cargo = squad.fleets.where(planet: planet).find(cargo_params[:id])
      @quantity = cargo_params[:quantity].to_i
      ShipFleet.new(@quantity, @cargo, @carrier).embark!
      GroupFleet.new(planet).group!
    end

    redirect_to_fleet_edit(@carrier, planet: planet, squad: squad, unit_id: @carrier.unit_id)
  rescue ActiveRecord::RecordNotFound
    redirect_to root_path
  end

  def disembark
    @carrier = current_squad.fleets.find(params[:id])
    planet = @carrier.planet
    squad = @carrier.squad

    @carrier.with_lock do
      @carrier.reload
      @cargo = @carrier.cargo.find(cargo_params[:id])
      @quantity = cargo_params[:quantity].to_i
      ShipFleet.new(@quantity, @cargo, @carrier).disembark!
      GroupFleet.new(planet).group!
    end

    redirect_to_fleet_edit(@carrier, planet: planet, squad: squad, unit_id: @carrier.unit_id)
  rescue ActiveRecord::RecordNotFound
    redirect_to root_path
  end

  def build
    @squad = current_squad
    @carrier = @squad.fleets.find(params[:id])
    planet = @carrier.planet

    @carrier.with_lock do
      @carrier.reload
      @unit = Unit.find(build_params[:unit])
      is_structure = %w[Facility Outpost].include?(@unit.type)
      @facility = (!is_structure && @carrier.type == 'Facility') ? @carrier : nil
      @quantity = (%w[Warrior Facility Outpost].include?(@unit.type)) ? 1 : build_params[:quantity].to_i

      unless warrior_already_active?(@squad, @unit) || structure_already_on_planet?(planet, @unit)
        BuildFleet.new(@quantity, @unit, @squad, planet, @facility).build!
        GroupFleet.new(planet).group!
      end
    end

    redirect_to_fleet_edit(@carrier, planet: planet, squad: @squad, unit_id: @carrier.unit_id)
  rescue ActiveRecord::RecordNotFound
    redirect_to root_path
  end

  def cancel
    @squad = current_squad
    @round = Round.current
    @fleet = @squad.fleets.find(params[:id])

    if @round.strategy?
      ActiveRecord::Base.transaction do
        @fleet.with_lock do
          @fleet.reload
          if @fleet.cancelable?
            refund = @fleet.cancellation_refund
            @fleet.destroy!
            @squad.update!(credits: @squad.credits.to_i + refund) if refund > 0
          end
        end
      end
    end

    close_modal_response
  rescue ActiveRecord::RecordNotFound
    close_modal_response
  end

  def arm
    @armory = current_squad.fleets.find(params[:id])
    planet = @armory.planet
    squad = @armory.squad
    unit_id = @armory.unit_id

    @armory.with_lock do
      @armory.reload
      @fleet = squad.fleets.where(planet: planet).find(arm_params[:id])
      @quantity = arm_params[:quantity].to_i
      @armament = Unit.find(arm_params[:armament])
      ArmFleet.new(@fleet, @quantity, @armament).arm!
      GroupFleet.new(planet).group!
    end

    redirect_to_fleet_edit(@armory, planet: planet, squad: squad, unit_id: unit_id)
  rescue ActiveRecord::RecordNotFound
    redirect_to root_path
  end

  def upgrade
    @fleet = current_squad.fleets.find(upgrade_params[:id])
    SetLevel.new(@fleet).upgrade!
    redirect_to edit_fleet_path(@fleet)
  rescue ActiveRecord::RecordNotFound
    redirect_to root_path
  end

  def update
    @fleet = current_squad.fleets.find(params[:id])
    @fleet.update(description_params) if @fleet.describable?
    redirect_to edit_fleet_path(@fleet)
  rescue ActiveRecord::RecordNotFound
    redirect_to root_path
  end

  private

  def close_modal_response
    respond_to do |format|
      format.html do
        render html: <<~HTML.html_safe
          <script>
            if (window.parent && typeof window.parent.closeTacticalModalAndReload === 'function') {
              window.parent.closeTacticalModalAndReload();
            } else {
              window.top.location.href = '#{root_path}';
            }
          </script>
        HTML
      end
      format.js do
        render js: "if (window.parent && typeof window.parent.closeTacticalModalAndReload === 'function') { window.parent.closeTacticalModalAndReload(); } else { window.location.reload(); }"
      end
    end
  end

  def available_build_units(squad, fleet, setup)
    units = Unit.allowed_for(squad.faction.name).where.not(type: 'Armament')

    if fleet.type == 'Facility'
      units = units.where.not(type: %w[Facility Outpost])
    elsif fleet.type == setup.builder_unit
      units = units.where(type: %w[Facility Outpost])
      units = units.where.not(type: 'Facility') if Fleet.joins(:unit).where(planet: fleet.planet, units: { type: 'Facility' }).exists?
      units = units.where.not(type: 'Outpost')  if Fleet.joins(:unit).where(planet: fleet.planet, units: { type: 'Outpost' }).exists?
    end

    active_warrior_ids = Fleet.alive
                              .joins(:unit)
                              .where(squad_id: squad.id, units: { type: 'Warrior' })
                              .pluck(:unit_id)

    units = units.where.not(id: active_warrior_ids) if active_warrior_ids.any?
    units
  end

  def warrior_already_active?(squad, unit)
    unit.type == 'Warrior' && Fleet.alive.exists?(squad_id: squad.id, unit_id: unit.id)
  end

  def structure_already_on_planet?(planet, unit)
    return false unless %w[Facility Outpost].include?(unit.type)

    Fleet.joins(:unit).where(planet: planet, units: { type: unit.type }).exists?
  end

  def redirect_to_fleet_edit(fleet, planet:, squad:, unit_id:)
    target = Fleet.find_by(id: fleet.id) ||
             Fleet.where(planet: planet, squad: squad, unit_id: unit_id, carrier_id: nil).order(id: :asc).first ||
             Fleet.where(planet: planet, squad: squad, carrier_id: nil).order(id: :asc).first

    if target
      redirect_to edit_fleet_path(target)
    else
      redirect_to root_path
    end
  end

  def arm_params
    params.require(:custom).permit(:id, :quantity, :armament)
  end

  def upgrade_params
    params.require(:custom).permit(:id)
  end

  def fleet_params
    params.require(:fleet).permit(:destination, :quantity)
  end

  def cargo_params
    params.require(:custom).permit(:id, :quantity)
  end

  def build_params
    params.require(:fleet).permit(:quantity, :unit)
  end

  def description_params
    params.require(:fleet).permit(:description)
  end
end