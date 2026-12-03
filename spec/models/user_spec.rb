require 'rails_helper'

RSpec.describe User, type: :model do
  subject { build(:user) }

  describe 'associations' do
    it { is_expected.to belong_to(:squad).optional }
  end

  describe 'devise modules' do
    it 'includes expected Devise modules' do
      expect(User.devise_modules).to include(
        :database_authenticatable,
        :registerable,
        :recoverable,
        :rememberable,
        :trackable,
        :validatable
      )
    end
  end

  describe 'validations' do
    it { is_expected.to validate_presence_of(:email) }
    it { is_expected.to validate_uniqueness_of(:email).case_insensitive }
    it { is_expected.to allow_value('pilot@xwsg.test').for(:email) }
    it { is_expected.to_not allow_value('invalid_email').for(:email) }
    it { is_expected.to validate_presence_of(:password) }
    it { is_expected.to validate_length_of(:password).is_at_least(6) }
  end

  describe 'squad assignment' do
    it 'allows creating a user without a squad' do
      user = build(:user, squad: nil)
      expect(user).to be_valid
    end
  end
end