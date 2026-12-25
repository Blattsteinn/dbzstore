class ExpensesController < ApplicationController
  before_action :authenticate_admin!

  def new
    @expense = Expense.new(spent_on: Date.current, category: params[:category].presence_in(Expense::CATEGORIES))
  end

  def create
    @expense = Expense.new(expense_params)
    if @expense.save
      redirect_to helpers.expenses_list_path(@expense), notice: "Expense added."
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
      redirect_to helpers.expenses_list_path(@expense), notice: "Expense saved."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @expense = Expense.find(params[:id])
    @expense.destroy
    redirect_to helpers.expenses_list_path(@expense), notice: "Expense deleted."
  end

  def export
    send_data helpers.expenses_csv(Expense.order(:spent_on, :id)), filename: "expenses-#{Date.current}.csv", type: "text/csv"
  end

  private

  def expense_params
    params.expect(expense: [ :name, :note, :category, :amount_euros, :spent_on, :ends_on ])
  end
end
