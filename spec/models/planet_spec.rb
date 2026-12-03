require 'rails_helper'

RSpec.describe Planet, type: :model do
  let(:planet) { create(:planet) }
  let(:setup) { create(:setup) }
  let(:round) { Round.current }

  it { is_expected.to have_many :fleets }
  it { is_expected.to have_many :results }

  it 'has its attributes' do
    expect(planet).to be_an_instance_of(Planet)
    expect(planet.name).to be_a(String)
    expect(planet.sector).to be_a(Integer)
    expect(planet.population).to be_an(Integer)
    expect(planet.credits).to be_an(Integer)
    expect(planet.domination).to be_a(Hash)
    expect(planet.x).to be_an(Integer)
    expect(planet.y).to be_an(Integer)
  end

  it 'returns all its routes' do
    planet_b = create(:planet)
    route = create(:route, vector_a: planet, vector_b: planet_b, distance: 1)
    expect(planet.routes).to include(route)
  end

  it 'has a wormhole? and describes wormhole_to' do
    4.times { create(:planet) }
    setup.update(initial_wormholes: 2)
    SetWormhole.new.create!

    expect(Route.where(wormhole: true).count).to eq(2)
    wormhole = Route.where(wormhole: true).last
    planet_a = wormhole.vector_a
    planet_b = wormhole.vector_b

    expect(planet_a.wormhole?).to be true
    expect(planet_a.wormhole_to).to eq("Wormhole para: #{planet_b.name}")
    expect(planet_b.wormhole_to).to eq("Wormhole para: #{planet_a.name}")
  end

  before do
    @squad_a = create(:squad)
    @squad_b = create(:squad, name: 'Enemy Squad')
    @fleet_a = create(:fleet, squad: @squad_a, planet: planet)
    @fleet_b = create(:fleet, squad: @squad_b, planet: planet)
  end

  context '.fleets_seen by squad' do
    it 'finds planets where squad has fleets' do
      expect(Planet.seen_by(@squad_a)).to include(planet)
    end

    it 'does not include planets where squad has no fleets' do
      not_seen = create(:planet)
      expect(Planet.seen_by(@squad_a)).to_not include(not_seen)
    end

    it 'shows only one instance of planet' do
      create(:fleet, planet: planet, squad: @squad_a)
      planets = Planet.seen_by(@squad_a)
      expect(planets).to eq(planets.uniq)
    end

    it 'shows only squad fleets during strategy phase' do
      round.strategy!
      @fleet_a2 = create(:fleet, squad: @squad_a, planet: planet)
      expect(planet.fleets_seen_by(@squad_a)).to include(@fleet_a, @fleet_a2)
      expect(planet.fleets_seen_by(@squad_a)).to_not include(@fleet_b)
    end

    it 'shows all fleets during space_combat phase' do
      round.space_combat!
      expect(planet.fleets_seen_by(@squad_a)).to include(@fleet_a, @fleet_b)
    end
  end

  context '.fog_seen_by squad' do
    before do
      @round = Round.current
      @round.strategy!
      CreateResult.new.create!
    end

    it 'finds planets where squad had results' do
      expect(Planet.fog_seen_by(@squad_a)).to include(planet)
    end

    it 'does not include planets where squad has no results' do
      not_seen = create(:planet)
      expect(Planet.fog_seen_by(@squad_a)).to_not include(not_seen)
    end

    it 'shows only one instance of planet' do
      create(:result, planet: planet, squad: @squad_a)
      planets = Planet.fog_seen_by(@squad_a)
      expect(planets).to eq(planets.uniq)
    end

    it 'shows enemy fleets seen by squad' do
      expect(planet.fog_seen_by(@squad_a)).to include(@fleet_b.results.first)
    end

    it 'shows only enemy fleets seen by squad' do
      expect(planet.fog_seen_by(@squad_a)).to_not include(@fleet_a.results.first)
    end
  end

  it 'retrieves serialized domination data' do
    planet.domination = { 1 => 40, 2 => 60 }
    planet.save

    expect(planet.domination).to include(2 => 60)
    expect(planet.domination[1]).to eq(40)
    expect(planet.domination[2]).to_not eq(40)
  end

  it 'has an image' do
    expect(planet.image).to eq("planets/#{planet.name.downcase}.png")
  end

  it 'returns present squads' do
    expect(planet.squads).to include(@squad_a, @squad_b)
  end

  it 'checks if it has enemy squads' do
    expect(planet.under_attack?).to be true
    @fleet_b.update(planet: create(:planet))
    expect(planet.under_attack?).to_not be true
  end

  it 'returns fleet influence' do
    expect(planet.fleets_influence).to include([@squad_a, @fleet_a.credits])
    expect(planet.fleets_influence).to include([@squad_b, @fleet_b.credits])
  end

  it 'returns an empty random planet' do
    planet_a = create(:planet)
    planet_b = create(:planet)
    random_planet = Planet.random
    expect([planet_a, planet_b]).to include(random_planet)
  end

  it 'returns its total income' do
    @setup = setup
    expect(planet.income).to eq(planet.credits * @setup.planet_income_ratio)
  end
end