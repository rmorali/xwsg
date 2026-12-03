require 'rails_helper'

RSpec.describe GroupFleet, type: :service do
  before(:each) do
    @planet = create(:planet)
    @squad = create(:squad)
    @fighter = create(:unit, type: 'Fighter', groupable: true)
    @capital_ship = create(:unit, type: 'CapitalShip', groupable: false)
    @facility = create(:unit, type: 'Facility', groupable: false)

    2.times do
      create(:fleet,
             unit: @fighter,
             squad: @squad,
             planet: @planet,
             quantity: 2,
             destination: @planet,
             arrives_in: nil,
             carrier: nil,
             ready_in: nil)
    end
  end

  it 'groups identical fleets' do
    expect(Fleet.all.count).to_not eq(1)
    GroupFleet.new(@planet).group!
    expect(Fleet.all.count).to eq(1)
  end

  it 'updates the quantity of the grouped fleet and keeps the latest round' do
    older_round = create(:round)
    newer_round = create(:round)
    first_fleet, second_fleet = Fleet.order(:id).to_a
    first_fleet.update!(round: older_round)
    second_fleet.update!(round: newer_round, ready_in: 0)

    GroupFleet.new(@planet).group!

    expect(Fleet.count).to eq(1)
    grouped = Fleet.first
    expect(grouped.quantity).to eq(4)
    expect(grouped.round).to eq(newer_round)
  end

  it 'does not group non-groupable fleets' do
    Fleet.first.update(unit: @capital_ship)
    GroupFleet.new(@planet).group!
    expect(Fleet.all.count).to_not eq(1)

    Fleet.first.update(unit: @facility)
    GroupFleet.new(@planet).group!
    expect(Fleet.all.count).to_not eq(1)
  end

  it 'does not group fleets with different armaments, blocked status, destination, carrier or production time' do
    base_fleet = Fleet.first
    base_fleet.update!(destination: nil, ready_in: 0, blocked: false, armament: nil)
    Fleet.last.destroy!

    armament = create(:unit, type: 'Armament')
    other_planet = create(:planet)
    carrier = create(:fleet, unit: @capital_ship, squad: @squad, planet: @planet, quantity: 1)

    create(:fleet, unit: @fighter, squad: @squad, planet: @planet, quantity: 1, armament: armament, ready_in: 0)
    create(:fleet, unit: @fighter, squad: @squad, planet: @planet, quantity: 1, blocked: true, ready_in: 0)
    create(:fleet, unit: @fighter, squad: @squad, planet: @planet, quantity: 1, destination: other_planet, ready_in: 0)
    create(:fleet, unit: @fighter, squad: @squad, planet: @planet, quantity: 1, carrier: carrier, ready_in: 0)
    create(:fleet, unit: @fighter, squad: @squad, planet: @planet, quantity: 1, ready_in: 2)

    expect {
      GroupFleet.new(@planet).group!
    }.not_to change(Fleet, :count)
  end

  it 'migrates associated Result records without raising foreign key errors when merging duplicates' do
    first_fleet, second_fleet = Fleet.order(:id).to_a
    round_1 = create(:round)
    round_2 = create(:round)

    res_1 = create(:result, round: round_1, fleet: first_fleet, unit: @fighter, squad: @squad, planet: @planet, quantity: 2)
    res_dup = create(:result, round: round_1, fleet: second_fleet, unit: @fighter, squad: @squad, planet: @planet, quantity: 2)
    res_2 = create(:result, round: round_2, fleet: second_fleet, unit: @fighter, squad: @squad, planet: @planet, quantity: 2)

    GroupFleet.new(@planet).group!

    expect(Fleet.count).to eq(1)
    expect(Result.find_by(id: res_1.id)&.fleet_id).to eq(first_fleet.id)
    expect(Result.find_by(id: res_dup.id)).to be_nil
    expect(Result.find_by(id: res_2.id)&.fleet_id).to eq(first_fleet.id)
  end
end