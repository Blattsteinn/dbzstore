class Serial < ApplicationRecord
    # One unique code = one unit of stock for a variant of a "serial" product.
    # A sold code is kept with available = false and linked to its order item.
    belongs_to :variant
    belongs_to :order_item, optional: true

    # Test code: claimed like any serial, but the order then takes the
    # "no code left" path (customer gets the without-code email, owner is alerted).
    NO_CODE_TEST = "NOCODE".freeze

    scope :available,    -> { where(available: true) }
    scope :oldest_first, -> { order(:id) }

    normalizes :code, with: ->(code) { code.strip }

    validates :code, presence: true

    def no_code_test?
        code == NO_CODE_TEST
    end
end
