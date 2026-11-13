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

    # Unsold codes are the shop's inventory, so they are encrypted in the database
    # (keys: config/application.rb). Non-deterministic - the same code encrypts
    # differently each time, so SQL can't search by code; compare in Ruby instead.
    encrypts :code

    normalizes :code, with: ->(code) { code.strip }

    validates :code, presence: true

    # True while this row's code is still stored as plain text (written before encryption).
    def plain_code?
        !encrypted_attribute?(:code)
    end

    def no_code_test?
        code == NO_CODE_TEST
    end
end
