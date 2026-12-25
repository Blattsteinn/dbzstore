class ExpensesController < ApplicationController
  before_action :authenticate_admin!

  def new
    @expense = Expense.new(spent_on: Date.current)
  end

  def create
    @expense = Expense.new(expense_params)
    if @expense.save
      redirect_to dashboard_expenses_path, notice: "Expense added."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    @expense = Expense.find(params[:id])
  end

  def update
    @expense = Expense.find(params[:id])
    if @expense.update(expense_params)
      redirect_to dashboard_expenses_path, notice: "Expense saved."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    Expense.find(params[:id]).destroy
    redirect_to dashboard_expenses_path, notice: "Expense deleted."
  end

  def export
    send_data helpers.expenses_csv(Expense.order(:spent_on, :id)), filename: "expenses-#{Date.current}.csv", type: "text/csv"
  end

  private

  def expense_params
    params.expect(expense: [ :name, :note, :category, :amount_euros, :spent_on, :ends_on ])
  end
end
