class Expense < ApplicationRecord
  include ExpenseDetails

  DURATION_CATEGORY = "marketing".freeze

  before_validation :clear_end_date, unless: -> { category == DURATION_CATEGORY }

  validates :spent_on, presence: true
  validates :ends_on, comparison: { greater_than_or_equal_to: :spent_on, message: "must be on or after the date" },
                      if: -> { ends_on && spent_on }

  scope :with_duration, -> { where.not(ends_on: nil) }

  def days
    (ends_on - spent_on).to_i + 1
  end

  def days_so_far
    ([ ends_on, Date.current ].min - spent_on).to_i.succ.clamp(0..)
  end

  def orders
    orders_between(spent_on, ends_on)
  end

  def previous_orders
    orders_between(spent_on - days_so_far, spent_on - 1)
  end

  private

  def orders_between(from, to)
    Order.where(status: Order::PURCHASED_STATUSES, created_at: from.beginning_of_day..to.end_of_day)
  end

  def clear_end_date
    self.ends_on = nil
  end
end
