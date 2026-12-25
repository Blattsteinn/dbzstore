require "test_helper"

class ExpenseTest < ActiveSupport::TestCase
  def build(**attributes)
    Expense.new({ name: "Railway", category: "hosting", amount: 2000, spent_on: Date.current }.merge(attributes))
  end

  test "name, category, amount and date are required" do
    assert build.valid?

    { name: "", category: nil, amount: nil, spent_on: nil }.each do |attribute, value|
      expense = build(attribute => value)

      assert_not expense.valid?, "#{attribute} should be required"
      assert expense.errors[attribute].any?
    end
  end

  test "only marketing keeps an end date, and it can't be before the start" do
    assert_equal Date.new(2026, 12, 14), build(category: "marketing", spent_on: "2026-12-01", ends_on: "2026-12-14").tap(&:validate).ends_on
    assert_nil build(category: "hosting", spent_on: "2026-12-01", ends_on: "2026-12-14").tap(&:validate).ends_on
    assert build(category: "marketing", spent_on: "2026-12-01", ends_on: "2026-12-01").valid?

    backwards = build(category: "marketing", spent_on: "2026-12-14", ends_on: "2026-12-01")
    assert_not backwards.valid?
    assert backwards.errors[:ends_on].any?
  end

  test "orders covers whole days from the first to the last, paid ones only" do
    expense = build(category: "marketing", spent_on: "2026-12-01", ends_on: "2026-12-02")
    times = { before: "2026-11-30 23:59:59", first: "2026-12-01 00:00:00", last: "2026-12-02 23:59:59", after: "2026-12-03 00:00:00" }
    orders = times.transform_values { |time| Order.create!(email: "a@example.com", status: "paid", created_at: Time.zone.parse(time)) }
    Order.create!(email: "a@example.com", created_at: Time.zone.parse("2026-12-01 12:00"))

    assert_equal orders.values_at(:first, :last), expense.orders.order(:created_at).to_a
  end

  test "a running expense is compared with as many days as have passed" do
    expense = build(category: "marketing", spent_on: "2026-12-10", ends_on: "2026-12-31")
    three_before = Order.create!(email: "a@example.com", status: "paid", created_at: Time.zone.parse("2026-12-07 00:00"))
    Order.create!(email: "a@example.com", status: "paid", created_at: Time.zone.parse("2026-12-06 23:59"))

    travel_to Time.zone.local(2026, 12, 12, 9) do
      assert_equal [ 22, 3 ], [ expense.days, expense.days_so_far ]
      assert_equal [ three_before ], expense.previous_orders.to_a
    end
    travel_to(Time.zone.local(2026, 12, 9, 9)) { assert_equal 0, expense.days_so_far }
    travel_to(Time.zone.local(2027, 2, 1, 9)) { assert_equal 22, expense.days_so_far }
  end

  test "the category must be a known one" do
    assert_not build(category: "unknown").valid?
  end

  test "the amount must be above zero and fit the column" do
    assert_not build(amount: 0).valid?
    assert_not build(amount_euros: "99999999999").valid?
    assert build(amount: Expense::MAX_AMOUNT).valid?
  end

  test "amount_euros= stores a euro amount in cents" do
    { "89.99" => 8999, "12" => 1200, "1,284.50" => 128450, "5,99" => 599, "€ 12" => 1200 }.each do |input, cents|
      expense = build(amount_euros: input)

      assert_equal cents, expense.amount, "amount_euros = #{input.inspect}"
      assert expense.valid?
    end
  end

  test "amount_euros= reports input it can't read once and keeps what was typed" do
    %w[abc -5 1.234].each do |input|
      expense = build(amount: nil, amount_euros: input)

      assert_not expense.valid?, "amount_euros = #{input.inspect} should be invalid"
      assert_equal [ "must be an amount in euros, like 12.99" ], expense.errors[:amount]
      assert_equal input, expense.amount_euros
    end
  end
end
