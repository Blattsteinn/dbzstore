module ExpenseDetails
  extend ActiveSupport::Concern

  CATEGORIES = %w[stock hosting fees marketing other].freeze
  MAX_AMOUNT = 100_000_000

  included do
    validates :name, presence: true
    validates :category, inclusion: { in: CATEGORIES, message: "must be chosen" }
    validates :amount, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: MAX_AMOUNT,
                                       message: "must be between €0.01 and €1,000,000" },
                       unless: :unreadable_amount?
    validate :amount_euros_readable
  end

  def amount_euros
    return @amount_euros_input if @amount_euros_input

    format("%.2f", amount / 100.0) if amount
  end

  def amount_euros=(value)
    @amount_euros_input = nil
    return self.amount = nil if value.to_s.delete("€ ").strip.empty?

    if (cents = Euros.to_cents(value))
      self.amount = cents
    else
      @amount_euros_input = value.to_s
    end
  end

  private

  def unreadable_amount?
    @amount_euros_input.present?
  end

  def amount_euros_readable
    errors.add(:amount, "must be an amount in euros, like 12.99") if unreadable_amount?
  end
end
