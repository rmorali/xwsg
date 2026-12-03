require 'rails_helper'

RSpec.describe Route, type: :model do
  it { is_expected.to belong_to :vector_a }
  it { is_expected.to belong_to :vector_b }

  before do
    @planet_a = create(:planet)
    @planet_b = create(:planet)
    @planet_c = create(:planet)
    @planet_d = create(:planet)
    @route1 = create(:route, vector_a: @planet_a, vector_b: @planet_b, distance: 1)
    @route2 = create(:route, vector_a: @planet_b, vector_b: @planet_c, distance: 1)
    @route3 = create(:route, vector_a: @planet_c, vector_b: @planet_d, distance: 1)
    @fleet = create(:fleet, planet: @planet_a)
  end

  it 'returns back and forth edges' do
    edges = Route.edges
    expect(edges.count).to eq(6)
  end

  describe '.connected_planets' do
    it 'returns directly connected planets in both directions' do
      expect(Route.connected_planets(@planet_b)).to contain_exactly(@planet_a, @planet_c)
      expect(Route.connected_planets(nil)).to be_empty
    end
  end

  describe '.in_range_for' do
    it 'returns empty when nil or unit has no hyperdrive' do
      expect(Route.in_range_for(nil)).to be_empty

      no_hyperdrive_unit = create(:unit, hyperdrive: 0)
      no_hyperdrive_fleet = create(:fleet, unit: no_hyperdrive_unit, planet: @planet_a)
      expect(Route.in_range_for(no_hyperdrive_fleet)).to be_empty
    end

    it 'returns all connected planets when passed a Planet' do
      expect(Route.in_range_for(@planet_b)).to contain_exactly(@planet_a, @planet_c)
    end

    it 'allows units with hyperdrive and free_jump to reach adjacent planets regardless of allied presence' do
      free_jump_unit = create(:unit, type: 'Warrior', hyperdrive: 1, free_jump: true, groupable: false)
      free_jump_fleet = create(:fleet, unit: free_jump_unit, planet: @planet_a)

      expect(Route.in_range_for(free_jump_fleet)).to contain_exactly(@planet_b)
    end

    it 'restricts units without free_jump to adjacent planets with allied fleets' do
      restricted_unit = create(:unit, type: 'Fighter', hyperdrive: 1, free_jump: false)
      restricted_fleet = create(:fleet, unit: restricted_unit, planet: @planet_a)

      expect(Route.in_range_for(restricted_fleet)).to be_empty

      create(:fleet, squad: restricted_fleet.squad, planet: @planet_b)
      expect(Route.in_range_for(restricted_fleet)).to contain_exactly(@planet_b)
    end
  end

  describe '#wormhole?' do
    it 'reflects whether the route is a wormhole' do
      expect(@route1.wormhole?).to be_falsey
      wormhole = create(:route, vector_a: @planet_a, vector_b: @planet_d, distance: 2, wormhole: true)
      expect(wormhole.wormhole?).to be true
    end
  end

  context 'related to paths' do
    it 'finds the shortest path' do
      path = Route.path(@planet_a, @planet_d)
      expect(path).to eq([@planet_a, @planet_b, @planet_c, @planet_d])

      reverse_path = Route.path(@planet_d, @planet_a)
      expect(reverse_path).to eq([@planet_d, @planet_c, @planet_b, @planet_a])
    end

    it 'calculates its cost' do
      cost = Route.cost(@planet_a, @planet_d)
      expect(cost).to eq(3)
    end

    it 'always finds the shortest shortcut' do
      create(:route, vector_a: @planet_a, vector_b: @planet_d, distance: 2)
      path = Route.path(@planet_a, @planet_d)
      expect(path).to eq([@planet_a, @planet_d])

      cost = Route.cost(@planet_a, @planet_d)
      expect(cost).to eq(2)
    end
  end
end