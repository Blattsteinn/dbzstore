class AddStripeFeeToOrders < ActiveRecord::Migration[8.1]
  def change
    add_column :orders, :stripe_fee, :integer
  end
end
