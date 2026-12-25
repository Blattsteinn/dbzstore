require "test_helper"

class RecurringExpensesControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    travel_to Time.zone.local(2026, 12, 25, 12)
    @recurring = RecurringExpense.create!(name: "Railway", category: "hosting", amount: 2000, day: 1)
    @attributes = { name: "Resend", day: "28", amount_euros: "18,50", category: "hosting" }
    @list = dashboard_expenses_url(tab: "repeating")
  end

  def sign_in_as_admin
    sign_in User.create!(email: "admin@example.com", password: "password123", admin: true)
  end

  def assert_every_action_redirects_to(path)
    assert_no_difference "RecurringExpense.count" do
      get new_recurring_expense_url
      assert_redirected_to path
      post recurring_expenses_url, params: { recurring_expense: @attributes }
      assert_redirected_to path
      get edit_recurring_expense_url(@recurring)
      assert_redirected_to path
      patch recurring_expense_url(@recurring), params: { recurring_expense: @attributes }
      assert_redirected_to path
      delete recurring_expense_url(@recurring)
      assert_redirected_to path
    end
    assert_equal "Railway", @recurring.reload.name
  end

  test "every action redirects unauthenticated visitors to sign in" do
    assert_every_action_redirects_to new_user_session_path
  end

  test "every action blocks non-admin users" do
    sign_in User.create!(email: "user@example.com", password: "password123")
    assert_every_action_redirects_to root_path
  end

  test "admin can add a repeating expense for a later day" do
    sign_in_as_admin
    get new_recurring_expense_url
    assert_select "input[name='recurring_expense[day]'][value='25']"

    assert_no_difference "Expense.count" do
      post recurring_expenses_url, params: { recurring_expense: @attributes }
    end

    assert_redirected_to @list
    assert_equal [ 28, 1850, "hosting", Date.new(2026, 12, 28) ],
                 RecurringExpense.find_by!(name: "Resend").values_at(:day, :amount, :category, :next_on)
  end

  test "one that repeats today is recorded right away" do
    sign_in_as_admin
    post recurring_expenses_url, params: { recurring_expense: @attributes.merge(day: "25") }

    assert_equal [ [ "Resend 2026-12-25", Date.new(2026, 12, 25) ] ], Expense.pluck(:name, :spent_on)
    assert_equal Date.new(2027, 1, 25), RecurringExpense.find_by!(name: "Resend").next_on
  end

  test "a past start date fills in the months since then" do
    sign_in_as_admin
    post recurring_expenses_url, params: { recurring_expense: @attributes.merge(starts_on: "2026-10-01") }

    assert_equal [ "Resend 2026-10-28", "Resend 2026-11-28" ], Expense.order(:spent_on).pluck(:name)
    assert_equal "Repeating expense added. 2 expenses filled in up to today.", flash[:notice]
  end

  test "the start date can't be changed later" do
    sign_in_as_admin
    get edit_recurring_expense_url(@recurring)
    assert_select "input[name='recurring_expense[starts_on]']", count: 0

    patch recurring_expense_url(@recurring), params: { recurring_expense: { name: "Railway", starts_on: "2026-01-01" } }

    assert_equal Date.new(2026, 12, 25), @recurring.reload.starts_on
    assert_empty Expense.all
  end

  test "invalid params re-render the forms" do
    sign_in_as_admin

    assert_no_difference "RecurringExpense.count" do
      post recurring_expenses_url, params: { recurring_expense: @attributes.merge(day: "40") }
    end
    assert_response :unprocessable_entity
    assert_select "[role=alert] li", text: "Day must be between 1 and 31"

    patch recurring_expense_url(@recurring), params: { recurring_expense: { name: "" } }
    assert_response :unprocessable_entity
    assert_equal "Railway", @recurring.reload.name
  end

  test "admin can update a repeating expense" do
    sign_in_as_admin
    get edit_recurring_expense_url(@recurring)
    assert_response :ok

    patch recurring_expense_url(@recurring), params: { recurring_expense: { amount_euros: "25" } }

    assert_redirected_to @list
    assert_equal [ 2500, Date.new(2027, 1, 1) ], @recurring.reload.values_at(:amount, :next_on)
  end

  test "deleting a repeating expense keeps the expenses it added" do
    Expense.create!(name: "Railway", category: "hosting", amount: 2000, spent_on: "2026-12-01", monthly: true)
    sign_in_as_admin

    assert_no_difference "Expense.count" do
      delete recurring_expense_url(@recurring)
    end

    assert_redirected_to @list
    assert_empty RecurringExpense.all
  end
end
