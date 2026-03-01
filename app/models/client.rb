class Client < ApplicationRecord
  validates :name, presence: { message: "Le nom est obligatoire" }
  validates :phone_number, presence: { message: "Le numéro de téléphone est obligatoire" }
  validates :phone_number, uniqueness: { scope: :establishment_id, message: "Ce numéro de téléphone existe déjà dans cet établissement" }
  has_many :sales
  belongs_to :establishment, foreign_key: :establishment_id, dependent: :destroy
end
