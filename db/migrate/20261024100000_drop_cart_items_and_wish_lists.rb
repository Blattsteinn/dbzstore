# Leftovers from a cart/wishlist that was never built: the storefront is
# userless, and neither table has a model, controller or view.
class DropCartItemsAndWishLists < ActiveRecord::Migration[8.1]
  def change
    drop_table :cart_items do |t|
      t.references :product, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.integer :quantity, null: false
      t.timestamps
    end

    drop_table :wish_lists do |t|
      t.references :user, null: false, foreign_key: true
      t.references :variant, null: false, foreign_key: true
      t.integer :quantity, default: 1, null: false
      t.timestamps
    end
  end
end
