class BattleReport < ApplicationRecord
  belongs_to :round
  belongs_to :squad
  belongs_to :planet, optional: true

  validates :planet_id, uniqueness: {
    scope: %i[round_id squad_id],
    message: 'já possui uma estratégia registrada para este esquadrão neste turno'
  }, allow_nil: true

  validate :round_must_not_be_finished, on: :update

  private

  def round_must_not_be_finished
    current_round = Round.current
    if round == current_round && !current_round&.finished?
      return
    end

    errors.add(:round, 'já foi encerrado e a estratégia não pode mais ser alterada')
  end
end