class AddEndsOnToExpenses < ActiveRecord::Migration[8.1]
  def change
    add_column :expenses, :ends_on, :date
  end
end
