class Expense < ApplicationRecord
  include ExpenseDetails

  DURATION_CATEGORY = "marketing".freeze

  before_validation :clear_end_date, unless: -> { category == DURATION_CATEGORY }

  validates :spent_on, presence: true
  validates :ends_on, comparison: { greater_than_or_equal_to: :spent_on, message: "must be on or after the date" },
                      if: -> { ends_on && spent_on }

  scope :with_duration, -> { where.not(ends_on: nil) }

  def self.order_totals(expenses)
    Order.where(status: Order::PURCHASED_STATUSES)
         .joins("JOIN expenses ON orders.created_at >= expenses.spent_on AND orders.created_at < expenses.ends_on + 1")
         .left_joins(:order_items)
         .where(expenses: { id: expenses.map(&:id) })
         .group("expenses.id")
         .pluck("expenses.id", Arel.sql("COUNT(DISTINCT orders.id)"),
                Arel.sql("SUM(#{Order::ITEM_NET_SQL})"), Arel.sql("SUM(#{Order::ITEM_FEE_SQL})"),
                Arel.sql("SUM(#{Order::ITEM_COST_SQL})"))
         .to_h { |id, orders, net, fees, costs| [ id, { orders: orders, net: net.to_i, fees: fees.to_i, costs: costs.to_i } ] }
  end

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
