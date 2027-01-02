class Round < ApplicationRecord
  enum :phase, { strategy: 0, space_combat: 1, finished: 2 }

  has_many :fleets
  has_many :results
  has_many :battle_reports, dependent: :destroy

  scope :results_for, ->(squad) { joins(:results).where(results: { squad: squad }).group("rounds.id") }

  def self.current
    reset! if count.zero?
    last
  end

  def self.game_started?
    Fleet.exists? || Squad.sum(:credits).to_i.positive? || current.number.positive?
  end

  def self.reset!
    delete_all
    reset_pk_sequence!
    create!(id: 0, phase: :strategy)
  end

  def number
    id.to_i
  end

  def next_phase!
    if strategy?
      space_combat!
      Fleet.unscoped.where(blocked: true).update_all(blocked: false)
      Result.unscoped.where(round_id: id, blocked: true).update_all(blocked: false)
    else
      finished!
    end
    Round.create if finished?
  end
end