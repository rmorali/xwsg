class SquadsController < ApplicationController
  before_action :authenticate_user!
  before_action :require_squad!, except: %i[index new create enlist]
  respond_to :html, :js

  def index; end

  def new
    return redirect_to map_squads_path if current_squad.present?

    @squad = Squad.new
    load_form_collections
  end

  def create
    return redirect_to map_squads_path if current_squad.present?

    if Round.game_started?
      return redirect_to new_squad_path, alert: 'A partida já foi iniciada. Não é possível criar um novo esquadrão — aliste-se em um existente.'
    end

    @squad = Squad.new(squad_params)
    @squad.color = resolve_color(squad_params[:color])
    @squad.credits = 0
    @squad.metals = 0
    @squad.rare_elements = 0
    @squad.map_ratio = 100

    if @squad.save
      current_user.update(squad: @squad)
      if @squad.ai?
        AiFleet.new(@squad).act!
        GameLogic.new.check_state!
      end
      redirect_to map_squads_path
    else
      load_form_collections
      render :new, status: :unprocessable_entity
    end
  end

  def enlist
    return redirect_to map_squads_path if current_squad.present?

    squad = available_enlist_squads.find_by(id: params[:id])
    unless squad
      return redirect_to new_squad_path, alert: 'Esquadrão indisponível para alistamento.'
    end

    current_user.update!(squad: squad)
    redirect_to map_squads_path, notice: "Você se alistou no esquadrão #{squad.name}!"
  end

  def edit
    @squad = current_squad
    return redirect_to new_squad_path unless @squad

    @colors = build_color_options(@squad.color)
    @taken_colors = Squad.where.not(id: @squad.id).where.not(color: [nil, '']).pluck(:color).map(&:upcase)
  end

  def update
    @squad = current_squad
    return redirect_to new_squad_path unless @squad

    color = squad_params[:color].blank? ? @squad.color : resolve_color(squad_params[:color], exclude_squad_id: @squad.id)

    if @squad.update(squad_params.merge(color: color))
      if @squad.ai? && Round.current&.strategy? && !@squad.ready?
        AiFleet.new(@squad).act!
        GameLogic.new.check_state!
      end
      redirect_back(fallback_location: edit_squad_path(@squad), notice: 'Parâmetros do esquadrão atualizados.')
    else
      @colors = build_color_options(@squad.color)
      @taken_colors = Squad.where.not(id: @squad.id).where.not(color: [nil, '']).pluck(:color).map(&:upcase)
      render :edit, status: :unprocessable_entity
    end
  end

  def ready
    squad = current_squad
    return redirect_to map_squads_path unless squad

    squad.with_lock do
      squad.reload
      squad.ready!
    end

    redirect_to map_squads_path
  end

  def map
    @squad = current_squad
    return redirect_to new_squad_path unless @squad

    @squad_credits = @squad.credits
    @setup = Setup.current
    @squad_gross_income = SetIncome.new(@squad, Planet.first, setup: @setup).total
    @squad_upkeep = @squad.upkeep_cost
    @squad_income = @squad_gross_income - @squad_upkeep
    @map_ratio = @squad.map_ratio.to_f / 100.0
    @map_x_adjust = 10
    @map_y_adjust = 70
    @planets = Planet.includes(fleets: %i[unit squad destination armament]).all.to_a
    @routes = Route.includes(:vector_a, :vector_b).to_a
    @seen_planet_ids = Planet.seen_by(@squad).pluck(:id).to_set
    @fog_seen_planet_ids = Planet.fog_seen_by(@squad).pluck(:id).to_set
    @cargo_by_carrier_id = @planets.flat_map(&:fleets).select { |f| f.carrier_id.present? }.group_by(&:carrier_id)
    @wormhole_routes_by_planet_id = Hash.new { |h, k| h[k] = [] }
    @routes.select(&:wormhole?).each do |route|
      @wormhole_routes_by_planet_id[route.vector_a.id] << route if route.vector_a
      @wormhole_routes_by_planet_id[route.vector_b.id] << route if route.vector_b
    end
    @round = Round.current
    @status = +''
    @squads = Squad.all

    eliminated_squad_ids = Squad.where.not(
      id: Fleet.joins(:unit)
               .where(units: { type: %w[CapitalShip Facility] })
               .select(:squad_id)
    ).pluck(:id).to_set

    @squads.each do |squad|
      @status << "<span style='color:#{squad.color}'>#{ERB::Util.html_escape(squad.name)} pronto!</span><br>" if squad.ready?
      @status << "<span style='color:#{squad.color}'>#{ERB::Util.html_escape(squad.name)} eliminado!</span><br>" if eliminated_squad_ids.include?(squad.id)
    end
  end

  private

  def load_form_collections
    @game_started = Round.game_started?
    @factions = Faction.all
    @colors = build_color_options(nil, include_current: false)
    @taken_colors = Squad.where.not(color: [nil, '']).pluck(:color).map(&:upcase)
    @existing_squads = available_enlist_squads
  end

  def available_enlist_squads
    admin_squad_ids = User.admin_squad_ids
    scope = Squad.includes(:faction).order(:name)
    admin_squad_ids.any? ? scope.where.not(id: admin_squad_ids) : scope
  end

  def resolve_color(selected, exclude_squad_id: nil)
    if selected == 'Random'
      scope = exclude_squad_id ? Squad.where.not(id: exclude_squad_id) : Squad.all
      in_use = scope.where.not(color: [nil, '']).pluck(:color).map(&:upcase)
      available_palette = Squad::TACTICAL_COLORS.values.reject { |hex| in_use.include?(hex.upcase) }
      return available_palette.sample if available_palette.any?

      return "##{([*('A'..'F'), *('7'..'9')] - %w[0 1 I O]).sample(6).join}"
    end

    Squad::TACTICAL_COLORS[selected] || selected
  end

  def build_color_options(current_hex, include_current: true)
    options = Squad::TACTICAL_COLORS.map { |name, hex| [name, hex] }
    if include_current && current_hex.present? && !Squad::TACTICAL_COLORS.value?(current_hex.upcase)
      options.unshift(["Atual (#{current_hex})", current_hex])
    end
    options << ['Random', 'Random']
  end

  def squad_params
    params.require(:squad).permit(:name, :color, :faction_id, :url, :map_ratio, :ai, :ai_level)
  end
end