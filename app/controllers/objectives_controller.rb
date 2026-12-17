class ObjectivesController < ApplicationController
  before_action :authenticate_user!

  def index
    @squad = current_user.squad
    @objectives = @squad ? @squad.objectives.order(:category, :title) : []
  end
end