require 'rails_helper'

RSpec.describe Setup, type: :model do
  let(:setup) { create(:setup) }

  it 'has its attributes' do
    expect(setup).to be_an_instance_of(Setup)
    expect(setup.planet_income_ratio).to be_a(Integer)
    expect(setup.initial_credits).to be_a(Integer)
    expect(setup.initial_planets).to be_a(Integer)
    expect(setup.initial_wormholes).to be_a(Integer)
    expect(setup.minimum_fleet_for_dominate).to be_a(Integer)
    expect(setup.minimum_fleet_for_build).to be_a(Integer)
    expect(setup.builder_unit).to be_a(String)
    expect(setup.ai).to be_truthy
    expect(setup.ai_level).to be_a(Integer)
    expect(setup.manual_combats_enabled).to be(true)
    expect(setup.external_combats_enabled?).to be(true)
  end

  it 'validates manual_combats_enabled as boolean' do
    invalid_setup = build(:setup, manual_combats_enabled: nil)
    expect(invalid_setup).not_to be_valid
    expect(invalid_setup.errors[:manual_combats_enabled]).to be_present
  end

  describe '.current' do
    it 'returns the most recent game settings record' do
      first_setup = create(:setup, initial_credits: 1000)
      second_setup = create(:setup, initial_credits: 2500)

      expect(Setup.current).to eq(second_setup)
      expect(Setup.current).not_to eq(first_setup)
    end
  end

  describe '#effective_combat_prompt' do
    it 'falls back to DEFAULT_COMBAT_SYSTEM_PROMPT when blank' do
      setup = build(:setup, combat_system_prompt: nil)
      expect(setup.effective_combat_prompt).to eq(Setup::DEFAULT_COMBAT_SYSTEM_PROMPT)

      setup.combat_system_prompt = '   '
      expect(setup.effective_combat_prompt).to eq(Setup::DEFAULT_COMBAT_SYSTEM_PROMPT)
    end

    it 'returns the custom combat prompt configured by the administrator when present' do
      setup = build(:setup, combat_system_prompt: 'Simule combates com foco em abordagem.')
      expect(setup.effective_combat_prompt).to eq('Simule combates com foco em abordagem.')
    end
  end

  describe '#effective_narrative_prompt' do
    it 'falls back to DEFAULT_NARRATIVE_SYSTEM_PROMPT when blank' do
      setup = build(:setup, narrative_system_prompt: nil)
      expect(setup.effective_narrative_prompt).to eq(Setup::DEFAULT_NARRATIVE_SYSTEM_PROMPT)

      setup.narrative_system_prompt = '   '
      expect(setup.effective_narrative_prompt).to eq(Setup::DEFAULT_NARRATIVE_SYSTEM_PROMPT)
    end

    it 'returns the custom prompt configured by the administrator when present' do
      setup = build(:setup, narrative_system_prompt: 'Narre no estilo documental imperial.')
      expect(setup.effective_narrative_prompt).to eq('Narre no estilo documental imperial.')
    end
  end
end