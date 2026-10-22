class NormalizeProductDeliverables < ActiveRecord::Migration[8.1]
  # Deliverables is now a validated choice (static | serial). The column default
  # was "static_value", which the old (hidden) form never produced; anything
  # that isn't "serial" becomes "static".
  def up
    change_column_default :products, :deliverables, from: "static_value", to: "static"
    execute "UPDATE products SET deliverables = 'static' WHERE deliverables <> 'serial'"
  end

  def down
    change_column_default :products, :deliverables, from: "static", to: "static_value"
  end
end
