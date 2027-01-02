class Users::RegistrationsController < Devise::RegistrationsController
  before_action :configure_sign_up_params, only: [:create]
  before_action :configure_account_update_params, only: [:update]
  before_action :load_registration_context, only: %i[new create]

  def create
    squad_id = sign_up_params[:squad_id].presence

    if squad_id.present?
      if User.admin_squad_ids.include?(squad_id.to_i) || !@available_squads.exists?(id: squad_id.to_i)
        build_resource(sign_up_params.except(:squad_id))
        resource.errors.add(:squad_id, 'selecionado é inválido ou indisponível para alistamento')
        clean_up_passwords resource
        set_minimum_password_length
        return render :new, status: :unprocessable_entity
      end
    elsif @game_started
      build_resource(sign_up_params)
      resource.errors.add(:base, 'A partida já foi iniciada. Não é possível criar um novo esquadrão — selecione um esquadrão existente para se alistar.')
      clean_up_passwords resource
      set_minimum_password_length
      return render :new, status: :unprocessable_entity
    end

    super
  end

  def update
    self.resource = resource_class.to_adapter.get!(send(:"current_#{resource_name}").to_key)
    prev_unconfirmed_email = resource.unconfirmed_email if resource.respond_to?(:unconfirmed_email)

    resource_updated = update_resource(resource, account_update_params)
    yield resource if block_given?

    if resource_updated
      set_flash_message_for_update(resource, prev_unconfirmed_email)
      bypass_sign_in resource, scope: resource_name if sign_in_after_change_password?
      redirect_to edit_user_registration_path(updated: 1)
    else
      clean_up_passwords resource
      set_minimum_password_length
      render :edit, status: :unprocessable_entity
    end
  end

  protected

  def load_registration_context
    @game_started = Round.game_started?
    admin_squad_ids = User.admin_squad_ids
    scope = Squad.includes(:faction).order(:name)
    @available_squads = admin_squad_ids.any? ? scope.where.not(id: admin_squad_ids) : scope
  end

  def configure_sign_up_params
    devise_parameter_sanitizer.permit(:sign_up, keys: [:squad_id])
  end

  def configure_account_update_params
    devise_parameter_sanitizer.permit(:account_update, keys: %i[email password password_confirmation current_password])
  end
end