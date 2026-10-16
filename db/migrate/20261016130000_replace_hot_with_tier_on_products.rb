class ReplaceHotWithTierOnProducts < ActiveRecord::Migration[8.1]
  # The "Hot" checkbox becomes a three-step rarity tier (common / rare / epic)
  # shown as a RarityBadge on storefront cards. Hot products were the old
  # purple "Popular" pill, which the design system continues as Epic.
  def up
    add_column :products, :tier, :string, default: "common", null: false
    execute "UPDATE products SET tier = 'epic' WHERE hot = TRUE"
    remove_column :products, :hot
  end

  def down
    add_column :products, :hot, :boolean, default: false, null: false
    execute "UPDATE products SET hot = TRUE WHERE tier = 'epic'"
    remove_column :products, :tier
  end
end
