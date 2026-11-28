class ResultsController < ApplicationController
  def index
    @squad = current_squad
    @enemies = Squad.all
    @round = Round.current
    @rounds = Round.results_for(@squad)
    @my_reports = BattleReport.where(squad: @squad, round: @rounds).index_by(&:round_id)
  end

  def create
    @round = Round.current
    @squad = current_squad

    unless @round&.space_combat?
      return redirect_back(fallback_location: results_path, alert: 'O combate deste turno não está ativo.')
    end

    ActiveRecord::Base.transaction do
      save_combat_results if params[:results].present?
      save_battle_strategy if params[:battle_report].present?
    end

    redirect_back(fallback_location: results_path, notice: 'Combate e estratégia salvos com sucesso.')
  rescue ActiveRecord::RecordInvalid => e
    redirect_back(fallback_location: results_path, alert: e.record.errors.full_messages.to_sentence)
  end

  private

  def save_combat_results
    params[:results].each do |id, attributes|
      result = Result.find(id.to_i)
      next unless result.round_id == @round.id

      permitted_attrs = attributes.permit(:blasted, :fled, :captured, :captor_id)
      result.update!(permitted_attrs)
    end
  end

  def save_battle_strategy
    return unless report_params[:round_id].to_i == @round.id

    report = BattleReport.find_or_initialize_by(
      round_id: @round.id,
      squad: @squad
    )
    report.content = report_params[:content].to_s.strip
    report.save!
  end

  def report_params
    params.require(:battle_report).permit(:round_id, :content)
  end
end