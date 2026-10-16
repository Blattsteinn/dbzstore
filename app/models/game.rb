class Game < ApplicationRecord
    has_many :tags, dependent: :destroy
end
