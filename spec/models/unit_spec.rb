require 'rails_helper'

RSpec.describe Unit, type: :model do
  let(:unit) { create(:unit) }
  let(:squad) { create(:squad) }

  it { is_expected.to have_many :fleets }

  it 'has its attributes' do
    expect(unit).to be_an_instance_of(Unit)
    expect(unit.name).to be_a(String)
    expect(unit.acronym).to be_a(String)
    expect(unit.type).to be_a(String)
    expect(unit.terrain).to be_a(String)
    expect(unit.hyperdrive).to be_an(Integer)
    expect(unit.credits).to be_an(Integer)
    expect(unit.producing_time).to be_an(Integer)
    expect(unit.influence_ratio).to be_an(Integer)
    expect(unit.weight).to be_an(Integer)
    expect(unit.capacity).to be_an(Integer)
    expect(unit.groupable).to be_truthy
    expect(unit.carriable).to be_truthy
    expect(unit.description).to be_a(String)
    expect(unit.shield).to be_an(Integer)
    expect(unit.hull).to be_an(Integer)
    expect([true, false, nil]).to include(unit.free_jump)
  end

  describe '#image' do
    it 'returns the normalized unit image path when the file exists' do
      unit.update(name: 'X-Wing*+.B')
      allow(File).to receive(:exist?).with("#{Rails.root}/app/assets/images/units/x-wingb.png").and_return(true)

      expect(unit.image).to eq('units/x-wingb.png')
    end

    it 'returns fallback image when unit image does not exist' do
      unit.update(name: 'Tie Qualquer Coisa')
      expect(unit.image).to eq('units/all_ships.jpg')
    end
  end

  describe '#facility?' do
    it 'returns true when type is Facility' do
      unit.type = 'Facility'
      expect(unit.facility?).to be true
    end

    it 'returns false when type is not Facility' do
      unit.type = 'Fighter'
      expect(unit.facility?).to be false
    end
  end

  describe '#can_hyperspace?' do
    it 'returns true when hyperdrive is 1 or greater' do
      unit.hyperdrive = 1
      expect(unit.can_hyperspace?).to be true
    end

    it 'returns false when hyperdrive is 0 or nil' do
      unit.hyperdrive = 0
      expect(unit.can_hyperspace?).to be false

      unit.hyperdrive = nil
      expect(unit.can_hyperspace?).to be false
    end
  end

  describe '#restricted_to_friendly_planets?' do
    it 'returns true when unit can hyperspace and does not have free_jump' do
      unit.hyperdrive = 2
      unit.free_jump = false

      expect(unit.restricted_to_friendly_planets?).to be true
    end

    it 'returns false when unit can hyperspace and has free_jump' do
      unit.hyperdrive = 2
      unit.free_jump = true

      expect(unit.restricted_to_friendly_planets?).to be false
    end

    it 'returns false when unit cannot hyperspace' do
      unit.hyperdrive = 0
      unit.free_jump = false

      expect(unit.restricted_to_friendly_planets?).to be false
    end
  end

  describe '#to_label' do
    it 'formats name, credits, and producing_time' do
      unit.assign_attributes(name: 'X-Wing', credits: 150, producing_time: 2)
      expect(unit.to_label).to eq('X-Wing: 150 - t: 2')
    end
  end

  context 'belongings' do
    before do
      @empire = create(:faction, name: 'Empire')
      @rebel = create(:faction, name: 'Rebel')
      @mercenary = create(:faction, name: 'Mercenary')
    end

    it 'calculates bitmask correctly' do
      unit.factions = %w[Empire Mercenary]
      expect(Unit.allowed_for('Mercenary')).to include(unit)
      expect(Unit.allowed_for('Rebel')).to_not include(unit)
    end

    it 'accepts a single faction string' do
      unit.factions = 'Empire'
      expect(unit.factions).to contain_exactly('Empire')
    end

    it 'has multiple factions' do
      unit.factions = %w[Empire Rebel]
      expect(unit.factions).to contain_exactly('Empire', 'Rebel')
      expect(unit.factions).to_not include('Mercenary')
    end

    it 'belongs to a squad' do
      unit.factions = %w[Empire Rebel]
      squad.update!(faction: @empire)

      expect(unit.belongs?(squad.faction)).to be true
    end
  end
end