class Variant < ApplicationRecord
    belongs_to :product, touch: true
    has_many :order_items, dependent: :nullify

    # Only used when the product's deliverables are "serial" (stock = number of serials).
    has_many :serials, -> { order(:id) }, dependent: :destroy
    accepts_nested_attributes_for :serials, allow_destroy: true,
        reject_if: ->(attrs) { attrs["code"].blank? }

    validates :stock, numericality: true

    # Bulk add from the product editor: one code per line, blank lines skipped.
    # Repeated codes are kept — each line is one unit of stock.
    def new_serial_codes=(text)
        text.to_s.lines.map(&:strip).compact_blank.each do |code|
            serials.build(code: code)
        end
    end

    def new_serial_codes
        nil
    end

    # Serials still for sale (stock of a serial variant).
    def available_serials
        serials.select { |serial| serial.available? && !serial.marked_for_destruction? }
    end

    def live_serials_count
        available_serials.size
    end

    # Takes the oldest available serial for a paid order item and keeps stock in
    # sync. Returns nil when none is left. Call inside a transaction: the row lock
    # stops two concurrent payments from getting the same code.
    def claim_serial!(order_item)
        serial = serials.available.oldest_first.lock.first
        return unless serial

        serial.update!(available: false, order_item: order_item)
        update!(stock: serials.available.count)
        serial
    end
end
