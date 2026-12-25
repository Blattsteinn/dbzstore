class AddSalePercentageToProducts < ActiveRecord::Migration[8.1]
  def change
    add_column :products, :sale_percentage, :integer, null: false, default: 0
  end
end
