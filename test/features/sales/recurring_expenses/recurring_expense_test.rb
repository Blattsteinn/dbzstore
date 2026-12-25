require "test_helper"

class RecurringExpenseTest < ActiveSupport::TestCase
  def create(day:, on:, **attributes)
    travel_to on.to_time(:utc) + 12.hours
    RecurringExpense.create!({ name: "Railway", category: "hosting", amount: 2000, day: day }.merge(attributes))
  end

  def add_due(on:)
    travel_to on.to_time(:utc) + 12.hours
    AddRecurringExpensesJob.perform_now
  end

  def dates
    Expense.order(:spent_on).pluck(:spent_on).map(&:iso8601)
  end

  test "name, category, price and a day from 1 to 31 are required" do
    recurring = RecurringExpense.new(day: 0)

    assert_not recurring.valid?
    assert_equal %i[amount category day name], recurring.errors.attribute_names.sort
    assert_not RecurringExpense.new(name: "A", category: "other", amount: 1, day: 32).valid?
    assert_not RecurringExpense.new(name: "A", category: "other", amount: 1, day: nil).valid?
  end

  test "the first date is the next time the day comes, today included" do
    assert_equal Date.new(2026, 12, 28), create(day: 28, on: Date.new(2026, 12, 25)).next_on
    assert_equal Date.new(2026, 12, 25), create(day: 25, on: Date.new(2026, 12, 25)).next_on
    assert_equal Date.new(2027, 1, 5), create(day: 5, on: Date.new(2026, 12, 25)).next_on
  end

  test "a past start date fills in every month up to today, once" do
    recurring = create(day: 20, on: Date.new(2026, 12, 25), starts_on: Date.new(2026, 9, 21))

    assert_equal 3, recurring.add_due_expenses
    assert_equal 0, recurring.add_due_expenses
    assert_equal %w[2026-10-20 2026-11-20 2026-12-20], dates
    assert_equal Date.new(2027, 1, 20), recurring.next_on
  end

  test "a future start date waits, also when the day changes" do
    recurring = create(day: 15, on: Date.new(2026, 12, 25), starts_on: Date.new(2027, 2, 10))
    assert_equal Date.new(2027, 2, 15), recurring.next_on

    recurring.update!(day: 5)
    assert_equal Date.new(2027, 3, 5), recurring.next_on
  end

  test "the start date is required and can't be a mistyped year" do
    [ nil, Date.new(206, 1, 1), 11.years.ago.to_date ].each do |date|
      recurring = RecurringExpense.new(name: "A", category: "other", amount: 1, day: 1, starts_on: date)

      assert_not recurring.valid?
      assert recurring.errors[:starts_on].any?
    end
  end

  test "adds one expense every month on that day" do
    create(day: 5, on: Date.new(2026, 12, 25))

    add_due(on: Date.new(2027, 1, 4))
    assert_empty dates

    3.times { add_due(on: Date.new(2027, 1, 5)) }
    assert_equal %w[2027-01-05], dates

    add_due(on: Date.new(2027, 2, 5))
    assert_equal %w[2027-01-05 2027-02-05], dates
    assert_equal [ "Railway 2027-02-05", "hosting", 2000, true ], Expense.order(:spent_on).last.values_at(:name, :category, :amount, :monthly)
  end

  test "day 31 uses the last day of shorter months and returns to 31" do
    create(day: 31, on: Date.new(2027, 1, 1))
    add_due(on: Date.new(2027, 4, 30))

    assert_equal %w[2027-01-31 2027-02-28 2027-03-31 2027-04-30], dates
  end

  test "an expense that was deleted is not added again" do
    create(day: 5, on: Date.new(2027, 1, 5))
    add_due(on: Date.new(2027, 1, 5))
    Expense.last.destroy
    add_due(on: Date.new(2027, 1, 6))

    assert_empty dates
  end

  test "moving the day after this month's was added waits for next month" do
    recurring = create(day: 5, on: Date.new(2027, 1, 5))
    recurring.add_due_expenses
    recurring.update!(day: 20)
    add_due(on: Date.new(2027, 1, 20))

    assert_equal %w[2027-01-05], dates
    assert_equal Date.new(2027, 2, 20), recurring.reload.next_on
  end

  test "changing the price leaves earlier expenses alone" do
    recurring = create(day: 5, on: Date.new(2027, 1, 5))
    recurring.add_due_expenses
    recurring.update!(amount_euros: "25,50")
    add_due(on: Date.new(2027, 2, 5))

    assert_equal [ 2000, 2550 ], Expense.order(:spent_on).pluck(:amount)
  end
end
