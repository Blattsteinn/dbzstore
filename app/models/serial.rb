class Serial < ApplicationRecord
    # One unique code = one unit of stock for a variant of a "serial" product.
    belongs_to :variant

    normalizes :code, with: ->(code) { code.strip }

    validates :code, presence: true, uniqueness: { scope: :variant_id }
end
