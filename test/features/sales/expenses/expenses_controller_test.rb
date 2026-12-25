require "test_helper"

class ExpensesControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @expense = Expense.create!(name: "Railway", category: "hosting", amount: 2000, spent_on: "2026-12-01")
    @attributes = { name: "Reddit ads", note: "Launch", category: "marketing", amount_euros: "45,50", spent_on: "2026-12-07" }
  end

  def sign_in_as_admin
    sign_in User.create!(email: "admin@example.com", password: "password123", admin: true)
  end

  def assert_every_action_redirects_to(path)
    assert_no_difference "Expense.count" do
      get new_expense_url
      assert_redirected_to path
      post expenses_url, params: { expense: @attributes }
      assert_redirected_to path
      get edit_expense_url(@expense)
      assert_redirected_to path
      patch expense_url(@expense), params: { expense: @attributes }
      assert_redirected_to path
      delete expense_url(@expense)
      assert_redirected_to path
      get export_expenses_url
      assert_redirected_to path
    end
    assert_equal "Railway", @expense.reload.name
  end

  test "every action redirects unauthenticated visitors to sign in" do
    assert_every_action_redirects_to new_user_session_path
  end

  test "every action blocks non-admin users" do
    sign_in User.create!(email: "user@example.com", password: "password123")
    assert_every_action_redirects_to root_path
  end

  test "the new form starts on today's date" do
    sign_in_as_admin
    get new_expense_url

    assert_response :ok
    assert_select "input[name='expense[spent_on]'][value='#{Date.current}']"
  end

  test "the new form can start on a category, ignoring unknown ones" do
    sign_in_as_admin

    get new_expense_url(category: "marketing")
    assert_select "select[name='expense[category]'] option[selected]", text: "Marketing"
    assert_select ".ar-field:not([hidden]) input[name='expense[ends_on]']"

    get new_expense_url(category: "nonsense")
    assert_response :ok
    assert_select "select[name='expense[category]'] option[selected]", count: 0
  end

  test "admin can add an expense" do
    sign_in_as_admin

    assert_difference "Expense.count", 1 do
      post expenses_url, params: { expense: @attributes }
    end

    assert_redirected_to dashboard_expenses_url(tab: "marketing")
    expense = Expense.find_by!(name: "Reddit ads")
    assert_equal [ "Launch", "marketing", 4550, Date.new(2026, 12, 7), false ],
                 expense.values_at(:note, :category, :amount, :spent_on, :monthly)
  end

  test "create with invalid params re-renders the form with what was typed" do
    sign_in_as_admin

    assert_no_difference "Expense.count" do
      post expenses_url, params: { expense: @attributes.merge(amount_euros: "abc") }
    end

    assert_response :unprocessable_entity
    assert_select "input[name='expense[amount_euros]'][value=abc]"
  end

  test "a marketing expense can have an end date" do
    sign_in_as_admin
    post expenses_url, params: { expense: @attributes.merge(ends_on: "2026-12-20") }
    assert_equal Date.new(2026, 12, 20), Expense.last.ends_on

    get edit_expense_url(Expense.last)
    assert_select ".ar-field:not([hidden]) input[name='expense[ends_on]'][value='2026-12-20']"
    get edit_expense_url(@expense)
    assert_select ".ar-field[hidden] input[name='expense[ends_on]']"
  end

  test "admin can update an expense" do
    sign_in_as_admin
    get edit_expense_url(@expense)
    assert_select "input[name='expense[amount_euros]'][value='20.00']"

    patch expense_url(@expense), params: { expense: { amount_euros: "25" } }

    assert_redirected_to dashboard_expenses_url
    assert_equal 2500, @expense.reload.amount
  end

  test "update with invalid params re-renders the edit form" do
    sign_in_as_admin
    patch expense_url(@expense), params: { expense: { name: "" } }

    assert_response :unprocessable_entity
    assert_equal "Railway", @expense.reload.name
  end

  test "the export holds every expense, oldest first, and defuses formulas" do
    Expense.create!(name: "=HYPERLINK(1)", note: "a, \"b\"", category: "other", amount: 128_450, spent_on: "2024-02-29")
    30.times { |i| Expense.create!(name: "Ž #{i}", category: "fees", amount: 5, spent_on: "2026-12-20", monthly: true) }
    sign_in_as_admin
    get export_expenses_url

    assert_response :ok
    assert_equal "text/csv", response.media_type
    assert_includes response.headers["Content-Disposition"], "expenses-#{Date.current}.csv"

    body = response.body.dup.force_encoding("UTF-8")
    assert body.start_with?("\uFEFFDate,")
    rows = CSV.parse(body.delete_prefix("\uFEFF"))
    assert_equal [ "Date", "Runs until", "Name", "Category", "Repeats", "Amount (EUR)", "Note" ], rows[0]
    assert_equal [ "2024-02-29", nil, "'=HYPERLINK(1)", "Other", "One-time", "1284.50", "a, \"b\"" ], rows[1]
    assert_equal [ "2026-12-01", nil, "Railway", "Hosting", "One-time", "20.00", "" ], rows[2]
    assert_equal [ "2026-12-20", nil, "Ž 0", "Fees", "Monthly", "0.05", "" ], rows[3]
    assert_equal 33, rows.size
  end

  test "admin can delete an expense" do
    sign_in_as_admin

    assert_difference "Expense.count", -1 do
      delete expense_url(@expense)
    end

    assert_redirected_to dashboard_expenses_url
  end
end
