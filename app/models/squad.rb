class Squad < ApplicationRecord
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

  def debit_credits(value)
    update(credits: credits - value) if value <= credits
  end

  def debit_resources(value)
    return false if value > credits
    debit_credits(value)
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