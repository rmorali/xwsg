class ResultsController < ApplicationController
  before_action :authenticate_user!
  before_action :require_squad!

  def index
    @squad = resolve_squad
    @enemies = Squad.all
    @round = Round.current
    @rounds = Round.results_for(@squad)
    @manual_combats_enabled = manual_combats_enabled?
    @my_reports = BattleReport.where(squad: @squad, round: @rounds)
                              .index_by { |r| [r.round_id, r.planet_id] }
  end

  def create
    @round = Round.current
    @squad = resolve_squad
    @manual_combats_enabled = manual_combats_enabled?

    return redirect_back(fallback_location: results_path, alert: 'Esquadrão não identificado.') unless @squad

    unless @round && !@round.finished?
      return redirect_back(fallback_location: results_path, alert: 'Este turno já foi encerrado e não pode mais ser editado.')
    end

    ActiveRecord::Base.transaction do
      if @manual_combats_enabled && params[:results].present? && @round.space_combat? && !@round.combat_simulated?
        save_combat_results
      end

      save_battle_strategy if params[:battle_reports].present?
    end

    notice_msg = @manual_combats_enabled ? 'Estratégias e resultados salvos com sucesso.' : 'Estratégia tática salva com sucesso.'
    redirect_back(fallback_location: results_path, notice: notice_msg)
  rescue ActiveRecord::RecordInvalid => e
    redirect_back(fallback_location: results_path, alert: e.record.errors.full_messages.to_sentence)
  end

  private

  def manual_combats_enabled?
    setup = Setup.current
    setup.nil? ? true : setup.manual_combats_enabled?
  end

  def resolve_squad
    current_squad
  end

  def save_combat_results
    involved_planet_ids = Result.where(round: @round, squad: @squad).distinct.pluck(:planet_id)

    params[:results].each do |id, attributes|
      result = Result.find(id.to_i)
      next unless result.round_id == @round.id
      next unless involved_planet_ids.include?(result.planet_id)

      permitted_attrs = attributes.permit(:blasted, :fled, :captured, :captor_id)
      result.update!(permitted_attrs)
    end
  end

  def save_battle_strategy
    return unless params[:round_id].to_i == @round.id
    return if @round.finished?

    involved_planet_ids = Result.where(round: @round, squad: @squad).distinct.pluck(:planet_id)

    params[:battle_reports].each do |planet_id_str, report_attrs|
      planet_id = planet_id_str.to_i
      next unless involved_planet_ids.include?(planet_id)

      content = report_attrs[:content].to_s.strip
      upsert_single_report(planet_id, content)
    end
  end

  def upsert_single_report(planet_id, content)
    report = BattleReport.find_or_initialize_by(
      round_id: @round.id,
      squad_id: @squad.id,
      planet_id: planet_id
    )
    report.content = content
    report.save!
  rescue ActiveRecord::RecordNotUnique
    report = BattleReport.find_by!(round_id: @round.id, squad_id: @squad.id, planet_id: planet_id)
    report.update!(content: content)
  end
end