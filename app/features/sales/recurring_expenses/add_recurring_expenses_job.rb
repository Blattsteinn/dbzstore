class AddRecurringExpensesJob < ApplicationJob
  queue_as :default

  def perform
    RecurringExpense.due.find_each(&:add_due_expenses)
  end
end
