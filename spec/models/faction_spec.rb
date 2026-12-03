require 'rails_helper'

RSpec.describe Faction, type: :model do
  it { is_expected.to have_many :squads }

  describe '.names' do
    it 'returns all faction names' do
      create(:faction, name: 'Empire')
      create(:faction, name: 'Mercenary')

      expect(Faction.names).to contain_exactly('Empire', 'Mercenary')
    end
  end

  describe '#image' do
    it 'returns the lowercase squad image path' do
      faction = build(:faction, name: 'Rebel')

      expect(faction.image).to eq('squads/rebel.png')
    end
  end
end