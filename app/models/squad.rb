class Squad < ApplicationRecord
  UPKEEP_RATE = 0.01
  CAPITAL_SHIP_DISCOUNT_MIN_ROUND = 4
  CAPITAL_SHIP_DISCOUNT_MIN_LEADER_POWER = 5000

  TACTICAL_COLORS = {
    'Vermelho'  => '#F87171',
    'Laranja'   => '#FB923C',
    'Amarelo'   => '#FACC15',
    'Lima'      => '#A3E635',
    'Verde'     => '#4ADE80',
    'Esmeralda' => '#2DD4BF',
    'Cyano'     => '#38BDF8',
    'Índigo'    => '#818CF8',
    'Roxo'      => '#C084FC',
    'Magenta'   => '#F472B6',
    'Prata'     => '#E2E8F0'
  }.freeze

  has_many :fleets
  belongs_to :faction
  has_many :users
  has_many :messages
  has_many :battle_reports, dependent: :destroy
  has_many :objectives, dependent: :nullify

  def debit_credits(value)
    update(credits: credits - value) if value <= credits
  end

  def debit_resources(value)
    return false if value > credits
    debit_credits(value)
  end

  def active_fleet_value
    fleets.alive
          .where(ready_in: [nil, 0])
          .includes(:unit, :armament)
          .sum do |fleet|
            unit_total = fleet.quantity.to_i * fleet.credits.to_i
            armament_total = fleet.armament ? (fleet.quantity.to_i * fleet.armament.credits.to_i) : 0
            unit_total + armament_total
          end
  end

  # Valor total da frota viva, incluindo unidades em construção (ready_in > 0)
  def total_fleet_value
    fleets.alive
          .includes(:unit, :armament)
          .sum do |fleet|
            unit_total = fleet.quantity.to_i * fleet.credits.to_i
            armament_total = fleet.armament ? (fleet.quantity.to_i * fleet.armament.credits.to_i) : 0
            unit_total + armament_total
          end
  end

  # Retorna o percentual inteiro de desconto para CapitalShips (0, 10 ou 20)
  def capital_ship_discount_pct
    current_round = Round.current
    return 0 if current_round.nil? || current_round.id.to_i < CAPITAL_SHIP_DISCOUNT_MIN_ROUND

    admin_squad_id = User.find_by(email: 'setup@xwsg.com')&.squad_id
    scope = admin_squad_id.present? ? Squad.where.not(id: admin_squad_id) : Squad.all

    leader_power = scope.map(&:total_fleet_value).max.to_i
    return 0 if leader_power < CAPITAL_SHIP_DISCOUNT_MIN_LEADER_POWER

    ratio = total_fleet_value.to_f / leader_power
    if ratio <= 0.40
      20
    elsif ratio <= 0.70
      10
    else
      0
    end
  end

  # Retorna o custo final ajustado de uma CapitalShip (ou preço base para outras classes)
  def effective_unit_cost(unit, quantity = 1)
    base_price = unit.credits.to_i * quantity.to_i
    return base_price unless unit.type == 'CapitalShip'

    discount = capital_ship_discount_pct
    return base_price if discount <= 0

    (base_price * (100 - discount) / 100.0).ceil
  end

  def upkeep_rate
    setup = Setup.current
    setup ? (setup.effective_upkeep_rate / 100.0) : UPKEEP_RATE
  end

  def upkeep_cost
    (active_fleet_value * upkeep_rate).round(2).ceil
  end

  def apply_upkeep!
    cost = upkeep_cost
    return 0 if cost <= 0

    new_credits = [credits.to_i - cost, 0].max
    update!(credits: new_credits)
    cost
  end

  def ready!
    state = case ready?
            when true then false
            when !true then true
            end
    update(ready: state)
    GameLogic.new.check_state!
  end

  def image
    "squads/#{faction.name.downcase}.png"
  end
end