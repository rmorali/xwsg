class Objective < ApplicationRecord
  belongs_to :faction, optional: true
  belongs_to :squad, optional: true

  scope :active, -> { where(active: true) }
  scope :available, -> { active.where(squad_id: nil) }
  scope :for_faction, ->(faction_id) { where(faction_id: [nil, faction_id]) }

  validates :title, :category, :description, presence: true
end