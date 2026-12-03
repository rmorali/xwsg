require 'rails_helper'

RSpec.describe BattleReport, type: :model do
  describe 'associations' do
    it { is_expected.to belong_to :round }
    it { is_expected.to belong_to :squad }
    it { is_expected.to belong_to(:planet).optional }
  end

  describe 'validations' do
    let(:round) { Round.current }
    let(:squad) { create(:squad) }
    let(:planet) { create(:planet) }

    it 'validates uniqueness of planet_id scoped to round_id and squad_id' do
      create(:battle_report, round: round, squad: squad, planet: planet)
      duplicate = build(:battle_report, round: round, squad: squad, planet: planet)

      expect(duplicate).to_not be_valid
      expect(duplicate.errors[:planet_id]).to include('já possui uma estratégia registrada para este esquadrão neste turno')
    end

    it 'allows the same squad to register reports for different planets in the same round' do
      other_planet = create(:planet)
      create(:battle_report, round: round, squad: squad, planet: planet)
      other_report = build(:battle_report, round: round, squad: squad, planet: other_planet)

      expect(other_report).to be_valid
    end

    it 'allows different squads to register reports for the same planet in the same round' do
      other_squad = create(:squad)
      create(:battle_report, round: round, squad: squad, planet: planet)
      other_squad_report = build(:battle_report, round: round, squad: other_squad, planet: planet)

      expect(other_squad_report).to be_valid
    end

    it 'allows multiple reports with nil planet_id (allow_nil: true)' do
      create(:battle_report, round: round, squad: squad, planet: nil)
      second_nil_report = build(:battle_report, round: round, squad: squad, planet: nil)

      expect(second_nil_report).to be_valid
    end

    describe 'round_must_not_be_finished on update' do
      it 'allows updating when report belongs to the current active round' do
        round.strategy!
        report = create(:battle_report, round: round, squad: squad, planet: planet, content: 'Plano inicial')

        expect(report.update(content: 'Plano revisado')).to be true
      end

      it 'prevents updating when the current round is finished' do
        round.strategy!
        report = create(:battle_report, round: round, squad: squad, planet: planet, content: 'Plano inicial')
        round.finished!

        expect(report.update(content: 'Tentativa tardia')).to be false
        expect(report.errors[:round]).to include('já foi encerrado e a estratégia não pode mais ser alterada')
      end

      it 'prevents updating when report belongs to a past round' do
        round.strategy!
        report = create(:battle_report, round: round, squad: squad, planet: planet, content: 'Plano inicial')
        create(:round, number: round.number + 1)

        expect(report.update(content: 'Tentativa retroativa')).to be false
        expect(report.errors[:round]).to include('já foi encerrado e a estratégia não pode mais ser alterada')
      end
    end
  end
end