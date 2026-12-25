class AddSaleEndsOnToProducts < ActiveRecord::Migration[8.1]
  def change
    add_column :products, :sale_ends_on, :date
  end
end
