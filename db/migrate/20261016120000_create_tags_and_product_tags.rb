class CreateTagsAndProductTags < ActiveRecord::Migration[8.1]
  def change
    # Reusable per-game labels, e.g. "14,000 stones", "144 Z-medals", "10 LRs".
    create_table :tags do |t|
      t.references :game, null: false, foreign_key: true, index: false
      t.string :name, null: false
      t.timestamps
    end
    add_index :tags, [:game_id, :name], unique: true

    # Join table: which tags are attached to which product.
    create_table :product_tags do |t|
      t.references :product, null: false, foreign_key: true, index: false
      t.references :tag, null: false, foreign_key: true
      t.timestamps
    end
    add_index :product_tags, [:product_id, :tag_id], unique: true
  end
end
