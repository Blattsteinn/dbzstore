require "csv"

module ExpensesHelper
  def expenses_list_path(expense)
    dashboard_expenses_path(tab: ("marketing" if expense.category == Expense::DURATION_CATEGORY))
  end

  def expenses_csv(expenses)
    CSV.generate("\uFEFF", headers: [ "Date", "Runs until", "Name", "Category", "Repeats", "Amount (EUR)", "Note" ], write_headers: true) do |csv|
      expenses.each do |expense|
        csv << [
          expense.spent_on.iso8601,
          expense.ends_on&.iso8601,
          excel_cell(expense.name),
          expense.category.humanize,
          expense.monthly? ? "Monthly" : "One-time",
          format("%.2f", expense.amount / 100.0),
          excel_cell(expense.note)
        ]
      end
    end
  end
end
