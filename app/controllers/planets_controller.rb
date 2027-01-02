class PlanetsController < ApplicationController
  before_action :authenticate_user!
  before_action :require_squad!, only: [:show]

  def index
    @planets = Planet.all
  end

  def show
    @planet = Planet.find(params[:id])
    @squad = resolve_squad
    @enemies = Squad.all
    @round = Round.current

    round_ids = Result.where(planet: @planet, squad: @squad).distinct.pluck(:round_id)
    @rounds = Round.where(id: round_ids).includes(results: [:unit, :squad, :planet, :captor, :carrier, :armament, :fleet])

    @my_reports = BattleReport.where(squad: @squad, round: @rounds, planet_id: [@planet.id, nil])
                              .index_by { |r| [r.round_id, r.planet_id] }
  end

  private

  def resolve_squad
    current_squad
  end
end