require 'rails_helper'

RSpec.describe SetWormhole, type: :service do
  before do
    @setup = create(:setup, initial_wormholes: 2)
    5.times { create(:planet) }
  end

  it 'creates the configured number of wormholes with distance 2' do
    SetWormhole.new.create!

    wormholes = Route.where(wormhole: true)
    expect(wormholes.count).to eq(2)
    expect(wormholes.pluck(:distance)).to all(eq(2))
  end

  it 'ensures each planet has at most one wormhole and no self-connections exist' do
    SetWormhole.new.create!

    wormholes = Route.where(wormhole: true)
    planet_ids = wormholes.flat_map { |r| [r.vector_a_id, r.vector_b_id] }

    expect(planet_ids.size).to eq(4)
    expect(planet_ids.uniq.size).to eq(4)
    wormholes.each do |route|
      expect(route.vector_a_id).not_to eq(route.vector_b_id)
    end
  end

  it 'does not create wormholes between planets that already have a normal route' do
    Planet.destroy_all
    p1 = create(:planet)
    p2 = create(:planet)
    p3 = create(:planet)
    p4 = create(:planet)

    # Bloqueia quase todos os pares com rotas normais, deixando apenas (p3, p4) livre
    create(:route, vector_a: p1, vector_b: p2, distance: 1, wormhole: false)
    create(:route, vector_a: p1, vector_b: p3, distance: 1, wormhole: false)
    create(:route, vector_a: p1, vector_b: p4, distance: 1, wormhole: false)
    create(:route, vector_a: p2, vector_b: p3, distance: 1, wormhole: false)
    create(:route, vector_a: p2, vector_b: p4, distance: 1, wormhole: false)

    SetWormhole.new.create!

    wormholes = Route.where(wormhole: true)
    expect(wormholes.count).to eq(1)
    expect([wormholes.first.vector_a_id, wormholes.first.vector_b_id]).to contain_exactly(p3.id, p4.id)
  end

  it 'replaces existing wormholes on re-run without deleting normal routes' do
    p1, p2 = Planet.limit(2).to_a
    normal_route = create(:route, vector_a: p1, vector_b: p2, distance: 1, wormhole: false)

    SetWormhole.new.create!
    first_wormhole_ids = Route.where(wormhole: true).pluck(:id)

    SetWormhole.new.create!
    second_wormhole_ids = Route.where(wormhole: true).pluck(:id)

    expect(Route.find_by(id: normal_route.id)).to be_present
    expect(second_wormhole_ids.count).to eq(2)
    expect(second_wormhole_ids).not_to match_array(first_wormhole_ids)
  end
end