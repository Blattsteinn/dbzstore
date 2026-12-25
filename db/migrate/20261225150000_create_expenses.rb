class CreateExpenses < ActiveRecord::Migration[8.1]
  def change
    create_table :expenses do |t|
      t.string :name, null: false
      t.string :note
      t.string :category, null: false
      t.integer :amount, null: false
      t.date :spent_on, null: false
      t.boolean :monthly, null: false, default: false

      t.timestamps
    end

    add_index :expenses, :spent_on
  end
end
