class CreateRecurringExpenses < ActiveRecord::Migration[8.1]
  def change
    create_table :recurring_expenses do |t|
      t.string :name, null: false
      t.string :category, null: false
      t.integer :amount, null: false
      t.integer :day, null: false
      t.date :starts_on, null: false
      t.date :next_on, null: false

      t.timestamps
    end

    add_index :recurring_expenses, :next_on
  end
end
