class RecurringExpensesController < ApplicationController
  before_action :authenticate_admin!

  def new
    @recurring_expense = RecurringExpense.new(day: Date.current.day)
  end

  def create
    @recurring_expense = RecurringExpense.new(params.expect(recurring_expense: [ :name, :day, :amount_euros, :category, :starts_on ]))
    if @recurring_expense.save
      added = @recurring_expense.add_due_expenses
      redirect_to dashboard_expenses_path(tab: "repeating"),
                  notice: [ "Repeating expense added.", ("#{helpers.pluralize(added, 'expense')} filled in up to today." if added.positive?) ].compact.join(" ")
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    @recurring_expense = RecurringExpense.find(params[:id])
  end

  def update
    @recurring_expense = RecurringExpense.find(params[:id])
    if @recurring_expense.update(recurring_expense_params)
      @recurring_expense.add_due_expenses
      redirect_to dashboard_expenses_path(tab: "repeating"), notice: "Repeating expense saved."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    RecurringExpense.find(params[:id]).destroy
    redirect_to dashboard_expenses_path(tab: "repeating"), notice: "Repeating expense deleted."
  end

  private

  def recurring_expense_params
    params.expect(recurring_expense: [ :name, :day, :amount_euros, :category ])
  end
end
