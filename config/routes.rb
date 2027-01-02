Rails.application.routes.draw do
  devise_for :admin_users, ActiveAdmin::Devise.config
  ActiveAdmin.routes(self)
  devise_for :users, controllers: { registrations: 'users/registrations' }

  root to: 'home#index'

  resources :dashboard
  resources :planets, only: [:index, :show]
  resources :units, only: [:index]
  resources :narratives, only: [:index]
  resources :objectives, only: [:index]

  resources :results do
    collection do
      post :save_report
      post :execute_combat
    end
  end

  resources :setups do
    collection do
      patch :new_game
      patch :finaliza_turno
      patch :reset_game
    end
  end

  resources :squads do
    collection do
      get :map
      post :ready
    end
    member do
      post :enlist
    end
  end

  resources :fleets do
    member do
      patch :move
      patch :embark
      patch :disembark
      patch :build
      patch :arm
      patch :upgrade
      patch :cancel
    end
  end
end