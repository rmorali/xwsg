class SetupsController < ApplicationController
  before_action :authenticate_user!
  before_action :ensure_admin!, only: %i[update new_game finaliza_turno reset_game]

  ALL_UNIT_TYPES = %w[
    Armament
    Artillery
    Bomber
    CapitalShip
    Facility
    Fighter
    Infantry
    Interceptor
    LightTransport
    Recon
    Warrior
  ].freeze

  def index
    @user = current_user
    @setup = Setup.current
    @units = available_builder_unit_types
    @influence_ratios = @setup.effective_influence_ratios
    @round = Round.current
  end

  def edit
    @setup = Setup.current
    @units = available_builder_unit_types
    @influence_ratios = @setup.effective_influence_ratios
  end

  def update
    @setup = Setup.find(params[:id])
    attrs = setup_params.to_h

    if attrs.key?('influence_ratios') && attrs['influence_ratios'].is_a?(Hash)
      allowed_types = available_builder_unit_types
      sanitized = attrs['influence_ratios'].each_with_object({}) do |(unit_type, value), acc|
        next unless allowed_types.include?(unit_type.to_s)
        acc[unit_type.to_s] = [value.to_i, 0].max
      end
      attrs['influence_ratios'] = @setup.effective_influence_ratios.merge(sanitized)
    end

    @setup.update(attrs)
    Squad.update_all(ai_level: attrs['ai_level']) if attrs['ai_level'].present?
    redirect_back(fallback_location: root_path)
  end

  def new_game
    if Fleet.none? && Squad.sum(:credits).to_i.zero?
      GameLogic.new.new_game!
      @round = Round.current
    else
      @round = Round.current
      redirect_to setups_path, alert: 'A partida já foi iniciada. Execute o Reset de Game antes de iniciar um novo jogo.'
    end
  end

  def finaliza_turno
    current_round = Round.current
    if current_round&.space_combat?
      Squad.update_all(ready: true, combat_ready: true)
    else
      Squad.update_all(ready: true)
    end
    GameLogic.new.check_state!
    @round = Round.current
  end

  def reset_game
    ActiveRecord::Base.transaction do
      admin_user = User.admins.first || User.find_by(email: 'setup@xwsg.com')
      admin_squad = Squad.find_by(id: admin_user&.squad_id) || Squad.order(:id).first

      # 1. Remove registros móveis respeitando as foreign keys
      BattleReport.delete_all
      Result.delete_all
      Fleet.delete_all

      # 2. Desvincula objetivos dos squads (preservando os registros do seeds)
      Objective.update_all(squad_id: nil, completed: false)

      # 3. Remove usuários jogadores (mantendo apenas administradores)
      User.where(admin: false).where.not(id: admin_user&.id).delete_all

      # 4. Mantém apenas o Squad do admin e zera todos os recursos/estados de partida
      if admin_squad.present?
        Squad.where.not(id: admin_squad.id).delete_all
        admin_squad.update_columns(
          credits: 0,
          metals: 0,
          rare_elements: 0,
          ready: nil,
          combat_ready: false,
          map_ratio: 100
        )
        admin_user&.update_columns(squad_id: admin_squad.id)
      else
        Squad.delete_all
      end

      # 5. Remove rotas de wormhole geradas na partida e limpa estado dinâmico dos planetas
      Route.where(wormhole: true).delete_all
      Planet.update_all(credits: 0, domination: nil)

      # 6. Reinicia as sequências do SQLite das tabelas móveis
      %w[battle_reports results fleets].each do |table_name|
        ActiveRecord::Base.connection.execute("DELETE FROM sqlite_sequence WHERE name = '#{table_name}'")
      end
      ActiveRecord::Base.connection.execute("DELETE FROM sqlite_sequence WHERE name = 'squads'") if admin_squad.blank?

      # 7. Reinicia o Round com turno zerado (id: 0, phase: strategy)
      Round.reset!
    end

    @round = Round.current
  end

  private

  def available_builder_unit_types
    db_types = Unit.distinct.where.not(type: [nil, '']).order(:type).pluck(:type)
    db_types.present? ? db_types : ALL_UNIT_TYPES
  end

  def ensure_admin!
    redirect_to setups_path, alert: 'Acesso restrito ao administrador.' unless current_user&.admin?
  end

  def setup_params
    params.require(:setup).permit(
      :planet_income_ratio,
      :upkeep_rate,
      :initial_credits,
      :initial_planets,
      :initial_wormholes,
      :minimum_fleet_for_dominate,
      :minimum_fleet_for_build,
      :upgrade_cost,
      :builder_unit,
      :ai,
      :ai_level,
      :manual_combats_enabled,
      :combat_system_prompt,
      :narrative_system_prompt,
      influence_ratios: {}
    )
  end
end