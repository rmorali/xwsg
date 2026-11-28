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
  end

  it 'returns game settings' do
    setup = Setup.new
    setup.save
    expect(Setup.current).to_not be_nil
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