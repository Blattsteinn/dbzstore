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
