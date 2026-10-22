class AddAvailableAndOrderItemToSerials < ActiveRecord::Migration[8.1]
  # A sold serial is kept (available = false) and linked to the order item it was
  # delivered with, so the admin can see which code a customer received.
  def change
    add_column :serials, :available, :boolean, default: true, null: false
    add_reference :serials, :order_item, foreign_key: true, null: true
    add_index :serials, [:variant_id, :available, :id]
  end
end
