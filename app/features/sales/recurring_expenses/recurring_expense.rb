class RecurringExpense < ApplicationRecord
  include ExpenseDetails

  DAYS = (1..31)
  EARLIEST_START = 10.years

  attribute :starts_on, default: -> { Date.current }

  validates :day, inclusion: { in: DAYS, message: "must be between 1 and 31" }
  validates :starts_on, presence: true
  validates :starts_on, comparison: { greater_than_or_equal_to: -> { EARLIEST_START.ago.to_date }, message: "can be at most 10 years ago" },
                        on: :create, allow_nil: true
  before_validation :schedule_next, if: -> { day_changed? && DAYS.cover?(day) && starts_on }

  scope :due, -> { where(next_on: ..Date.current) }

  def add_due_expenses
    added = 0
    with_lock do
      while next_on <= Date.current
        Expense.create!(name: "#{name} #{next_on.iso8601}", category: category, amount: amount, spent_on: next_on, monthly: true)
        update!(next_on: day_in(next_on.next_month))
        added += 1
      end
    end
    added
  end

  private

  def schedule_next
    month = next_on || starts_on
    self.next_on = day_in(month) >= starts_on ? day_in(month) : day_in(month.next_month)
  end

  def day_in(month)
    month.change(day: [ day, month.end_of_month.day ].min)
  end
end
