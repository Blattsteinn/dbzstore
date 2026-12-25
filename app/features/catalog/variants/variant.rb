class Variant < ApplicationRecord
    belongs_to :product, touch: true
    has_many :order_items, dependent: :nullify

    # Only used when the product's deliverables are "serial" (stock = number of serials).
    has_many :serials, -> { order(:id) }, dependent: :destroy
    accepts_nested_attributes_for :serials, allow_destroy: true,
        reject_if: ->(attrs) { attrs["code"].blank? }

    validates :stock, numericality: true
    validate :price_euros_parseable

    # The product editor takes prices in euros ("89.99", "1,284.50", "5,99");
    # they're stored in cents. Blank clears the price.
    def price_euros
        return @price_euros_input if @price_euros_input
        format("%.2f", price / 100.0) if price
    end

    def price_euros=(value)
        @price_euros_input = nil
        text = value.to_s.delete("€ ").strip
        return self.price = nil if text.empty?

        # "1,284.50" → thousands comma; "5,99" → decimal comma.
        text = text.include?(".") ? text.delete(",") : text.tr(",", ".")
        if text.match?(/\A\d+(\.\d{1,2})?\z/)
            self.price = (BigDecimal(text) * 100).round.to_i
        else
            @price_euros_input = value.to_s
        end
    end

    def sale_price
        return price unless product.on_sale?
        (price * (100 - product.sale_percentage) / 100.0).round
    end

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

    def price_euros_parseable
        errors.add(:price, "must be an amount in euros, like 12.99") if @price_euros_input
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
