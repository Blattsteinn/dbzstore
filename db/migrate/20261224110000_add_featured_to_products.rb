class AddFeaturedToProducts < ActiveRecord::Migration[8.1]
  def change
    add_column :products, :featured, :boolean, default: false, null: false
  end
end
