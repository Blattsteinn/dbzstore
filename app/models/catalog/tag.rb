class Tag < ApplicationRecord
    belongs_to :game
    has_many :product_tags, dependent: :destroy
    has_many :products, through: :product_tags

    validates :name, presence: true, uniqueness: { scope: :game_id, case_sensitive: false }

    scope :for_game_name, ->(name) { joins(:game).where(games: { name: name }) }
end
