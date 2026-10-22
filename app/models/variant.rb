class Variant < ApplicationRecord
    belongs_to :product, touch: true
    has_many :order_items, dependent: :nullify

    # Only used when the product's deliverables are "serial" (stock = number of serials).
    has_many :serials, -> { order(:id) }, dependent: :destroy
    accepts_nested_attributes_for :serials, allow_destroy: true,
        reject_if: ->(attrs) { attrs["code"].blank? }

    validates :stock, numericality: true

    # Bulk add from the product editor: one code per line. Blank lines and codes
    # this variant already has are skipped.
    def new_serial_codes=(text)
        existing = serials.map(&:code)
        text.to_s.lines.map(&:strip).compact_blank.uniq.each do |code|
            serials.build(code: code) unless existing.include?(code)
        end
    end

    def new_serial_codes
        nil
    end

    def live_serials_count
        serials.reject(&:marked_for_destruction?).size
    end
end
