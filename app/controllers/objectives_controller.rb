class ObjectivesController < ApplicationController
  before_action :authenticate_user!

  def index
    @squad = current_user.squad
    @objectives = @squad ? @squad.objectives.includes(:faction).order(:category, :title) : []
    @my_objective_ids = @objectives.map(&:id)

    @all_objectives = Objective.active.includes(:faction).order(:category, :title)
    @general_count = @all_objectives.count { |o| o.faction_id.nil? }
    @faction_count = @all_objectives.count { |o| o.faction_id.present? }
  end
end