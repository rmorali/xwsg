class ApplicationController < ActionController::Base
  protect_from_forgery with: :exception

  def after_sign_in_path_for(_resource)
    if current_user.squad
      map_squads_path
    elsif current_user == User.first
      map_squads_path
    else
      new_squad_path
    end
  end

  def current_squad
    current_user.squad if current_user
  end

  def require_squad!
    return if current_squad.present?

    redirect_to new_squad_path, alert: 'Crie um esquadrão ou aliste-se em um esquadrão existente para continuar.'
  end
end