class ResultsController < ApplicationController
  def index
    @squad = resolve_squad
    @enemies = Squad.all
    @round = Round.current
    @rounds = Round.results_for(@squad)
    @my_reports = BattleReport.where(squad: @squad, round: @rounds).index_by(&:round_id)
    @human_squads = Squad.where(ai: [false, nil])
  end

  def create
    return execute_combat if params[:commit_action] == 'execute'

    @round = Round.current
    @squad = resolve_squad

    return redirect_back(fallback_location: results_path, alert: 'Esquadrão não identificado.') unless @squad

    unless @round&.space_combat? && !@round.combat_simulated?
      return redirect_back(fallback_location: results_path, alert: 'Os combates deste turno já foram simulados ou não estão ativos.')
    end

    if @squad.combat_ready?
      return redirect_back(fallback_location: results_path, alert: 'Clique em AGUARDANDO para destravar sua estratégia antes de editar.')
    end

    ActiveRecord::Base.transaction do
      save_combat_results if params[:results].present?
      save_battle_strategy if params[:battle_report].present?
    end

    redirect_back(fallback_location: results_path, notice: 'Estratégia e resultados salvos com sucesso.')
  rescue ActiveRecord::RecordInvalid => e
    redirect_back(fallback_location: results_path, alert: e.record.errors.full_messages.to_sentence)
  end

  def execute_combat
    @round = Round.current
    @squad = resolve_squad

    return redirect_back(fallback_location: results_path, alert: 'Esquadrão não identificado.') unless @squad
    return redirect_back(fallback_location: results_path, alert: 'Turno inválido.') unless @round

    @round.with_lock do
      @round.reload
      @squad.reload

      unless @round.space_combat? && !@round.combat_simulated?
        return redirect_back(fallback_location: results_path, alert: 'Os combates deste turno já foram simulados.')
      end

      # Se o jogador já estava como "AGUARDANDO", cancela a confirmação para permitir nova edição
      if @squad.combat_ready?
        @squad.update!(combat_ready: false)
        return redirect_back(fallback_location: results_path, notice: 'Confirmação cancelada. Você pode editar sua estratégia novamente.')
      end

      # Salva os dados do formulário antes de marcar o jogador como pronto para o combate
      save_combat_results if params[:results].present?
      save_battle_strategy if params[:battle_report].present?
      @squad.update!(combat_ready: true)

      human_squads = Squad.where(ai: [false, nil])
      if human_squads.all?(&:combat_ready?)
        service = GeminiService.new(@round)
        if service.resolve_combats!
          Squad.update_all(combat_ready: false)
          return redirect_back(fallback_location: results_path, notice: 'Todos os comandantes confirmaram! Combates calculados pela IA e travados para edição.')
        else
          @squad.update!(combat_ready: false)
          return redirect_back(fallback_location: results_path, alert: "Falha ao executar combate com a IA: #{service.last_error}")
        end
      else
        pending_names = human_squads.where(combat_ready: false).pluck(:name).join(', ')
        return redirect_back(fallback_location: results_path, notice: "Sua ordem de execução foi registrada! Aguardando confirmação de: #{pending_names}.")
      end
    end
  rescue ActiveRecord::RecordInvalid => e
    redirect_back(fallback_location: results_path, alert: e.record.errors.full_messages.to_sentence)
  end

  private

  def resolve_squad
    current_squad || Squad.find_by(id: params[:squad_id]) || current_user&.squad
  end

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