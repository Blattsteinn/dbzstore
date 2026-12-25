class AddAdditionalCostToOrders < ActiveRecord::Migration[8.1]
  def change
    add_column :orders, :additional_cost, :integer, null: false, default: 0
  end
end
