class User < ApplicationRecord
  # Include default devise modules. Others available are:
  # :confirmable, :lockable, :timeoutable and :omniauthable
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :trackable, :validatable

  belongs_to :squad, optional: true

  scope :admins, -> { where(admin: true) }

  def self.admin_squad_ids
    admins.where.not(squad_id: nil).pluck(:squad_id)
  end
end
