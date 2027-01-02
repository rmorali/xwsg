require 'rails_helper'

RSpec.describe SquadsController, type: :controller do
  include Devise::Test::ControllerHelpers

  describe 'GET #map' do
    it 'redirects unauthenticated users to sign in' do
      get :map
      expect(response).to redirect_to(new_user_session_path)
    end

    it 'redirects users without a squad to new_squad_path' do
      user = create(:user, squad_id: nil)
      sign_in user
      get :map
      expect(response).to redirect_to(new_squad_path)
    end
  end

  describe 'POST #enlist' do
    it 'enlists an authenticated user without squad into an existing squad' do
      user = create(:user, squad_id: nil)
      squad = create(:squad)
      sign_in user

      post :enlist, params: { id: squad.id }

      expect(user.reload.squad).to eq(squad)
      expect(response).to redirect_to(map_squads_path)
    end

    it 'blocks enlisting into the admin squad' do
      admin_squad = create(:squad, name: 'Admin Squad')
      create(:user, email: 'setup@xwsg.com', squad_id: admin_squad.id)
      user = create(:user, squad_id: nil)
      sign_in user

      post :enlist, params: { id: admin_squad.id }

      expect(user.reload.squad).to be_nil
      expect(response).to redirect_to(new_squad_path)
    end
  end
end
