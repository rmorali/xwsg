require 'rails_helper'

RSpec.describe SetLevel, type: :service do
  let(:planet) { create(:planet) }
  let!(:setup) { create(:setup) }

  before(:each) do
    @squad_a = create(:squad)
    @squad_b = create(:squad)
    @fleet_a = create(:fleet, quantity: 10, squad: @squad_a, planet: planet, level: 0)
    @fleet_b = create(:fleet, quantity: 10, squad: @squad_b, planet: planet, level: 0)
  end

  it 'increments fleet level safely even when level starts as nil' do
    @fleet_a.update!(level: nil)

    SetLevel.new(@fleet_a).upgrade
    expect(@fleet_a.reload.level).to eq(1)

    SetLevel.new(@fleet_a).upgrade(2)
    expect(@fleet_a.reload.level).to eq(3)
  end

  it 'increments level in combats via CreateResult' do
    CreateResult.new.create!
    expect(@fleet_a.reload.level).to eq(1)
  end
end