require 'rails_helper'

RSpec.describe ShipFleet, type: :service do
  let(:planet) { create(:planet) }
  let(:squad) { create(:squad) }

  before do
    @strike_cruiser = create(:unit, type: 'CapitalShip', capacity: 20, hyperdrive: 1, free_jump: true, groupable: false)
    @fighter_unit = create(:unit, type: 'Fighter', weight: 1)
    @capital_ship = create(:fleet, unit: @strike_cruiser, squad: squad, planet: planet, quantity: 1, ready_in: 0)
    @xwing = create(:fleet, unit: @fighter_unit, quantity: 10, squad: squad, planet: planet)
    @ywing = create(:fleet, unit: @fighter_unit, quantity: 10, squad: squad, planet: planet)
    @bwing = create(:fleet, unit: @fighter_unit, quantity: 5, squad: squad, planet: planet)
  end

  context 'embark fleets' do
    it 'only embarks fleets that carrier can afford to' do
      ShipFleet.new(10, @xwing, @capital_ship).embark!
      ShipFleet.new(10, @ywing, @capital_ship).embark!
      ShipFleet.new(5, @bwing, @capital_ship).embark!

      expect(@capital_ship.cargo).to include(@xwing)
      expect(@capital_ship.cargo).to include(@ywing)
      expect(@capital_ship.cargo).to_not include(@bwing)

      ShipFleet.new(10, @xwing, @capital_ship).disembark!
      ShipFleet.new(5, @bwing, @capital_ship).embark!

      expect(@capital_ship.cargo).to include(@bwing)
    end

    it 'embarks fleets until reaching carrier capacity' do
      heavy_bomber = create(:unit, type: 'Bomber', weight: 3)
      @ywing.update!(unit: heavy_bomber)

      ShipFleet.new(10, @xwing, @capital_ship).embark!
      ShipFleet.new(10, @ywing, @capital_ship).embark!

      expect(@capital_ship.cargo).to include(@xwing)
      expect(@capital_ship.cargo).to include(@ywing)
      expect(@capital_ship.cargo.find_by(id: @xwing.id).quantity).to eq(10)
      expect(@capital_ship.cargo.find_by(id: @ywing.id).quantity).to eq(3)
      expect(Fleet.where(carrier: nil, unit: heavy_bomber).last.quantity).to eq(7)

      ShipFleet.new(3, @ywing, @capital_ship).disembark!
      corvette = create(:unit, weight: 15)
      @corvette = create(:fleet, quantity: 1, unit: corvette, squad: squad, planet: planet)

      ShipFleet.new(1, @corvette, @capital_ship).embark!
      expect(@capital_ship.cargo).to_not include(@corvette)
    end

    it 'embarks only the requested partial quantity even when full stack weight exceeds capacity' do
      heavy_bomber = create(:unit, type: 'Bomber', weight: 3)
      @ywing.update!(unit: heavy_bomber, quantity: 10) # peso total da pilha = 30 (> 20)

      ShipFleet.new(2, @ywing, @capital_ship).embark!

      expect(@ywing.reload.carrier).to eq(@capital_ship)
      expect(@ywing.quantity).to eq(2)
      expect(Fleet.where(carrier: nil, unit: heavy_bomber).last.quantity).to eq(8)
    end

    it 'embarks fleet in a carrier' do
      ShipFleet.new(10, @xwing, @capital_ship).embark!
      ShipFleet.new(10, @ywing, @capital_ship).embark!

      expect(@xwing.reload.carrier).to eq(@capital_ship)
      expect(@capital_ship.cargo).to include(@xwing)
      expect(@capital_ship.cargo).to include(@ywing)
    end

    it 'splits a partially embarked fleet' do
      ShipFleet.new(6, @xwing, @capital_ship).embark!

      expect(@capital_ship.cargo).to include(@xwing)
      expect(@capital_ship.cargo.first.quantity).to eq(6)
      expect(Fleet.where(carrier: nil, unit: @fighter_unit).where.not(id: @xwing.id).last.quantity).to eq(4)
    end
  end

  context 'disembark fleets' do
    it 'disembarks a fleet from a carrier' do
      ShipFleet.new(10, @xwing, @capital_ship).embark!
      expect(@capital_ship.cargo).to include(@xwing)

      ShipFleet.new(10, @xwing, @capital_ship).disembark!
      expect(@capital_ship.cargo).to_not include(@xwing)
    end

    it 'splits a partially disembarked fleet' do
      ShipFleet.new(10, @xwing, @capital_ship).embark!
      expect(@capital_ship.cargo).to include(@xwing)

      ShipFleet.new(6, @xwing, @capital_ship).disembark!
      expect(@capital_ship.cargo).to_not include(@xwing)
      expect(@capital_ship.cargo.first.quantity).to eq(4)
      expect(@xwing.reload.quantity).to eq(6)
    end
  end

  it 'updates cargo destination on embarking and disembarking' do
    destination_planet = create(:planet)
    Route.create(vector_a: @capital_ship.planet, vector_b: destination_planet, distance: 1)

    ShipFleet.new(10, @xwing, @capital_ship).embark!
    MoveFleet.new(@capital_ship, 1, destination_planet).order!

    @xwing.reload
    expect(@xwing.destination).to eq(destination_planet)
    expect(@xwing.arrives_in).to eq(@capital_ship.reload.arrives_in)

    ShipFleet.new(6, @xwing, @capital_ship).disembark!
    expect(@xwing.reload.destination).to be_nil
    expect(@xwing.arrives_in).to be_nil
  end
end