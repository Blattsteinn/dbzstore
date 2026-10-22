class OrderItem < ApplicationRecord
    belongs_to :order
    belongs_to :product
    belongs_to :variant

    # The serial code delivered with this item (serial products only).
    has_one :serial, dependent: :nullify
end
