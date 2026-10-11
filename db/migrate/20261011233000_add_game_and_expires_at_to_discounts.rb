class AddGameAndExpiresAtToDiscounts < ActiveRecord::Migration[8.1]
  def change
    add_column :discounts, :game_name, :string
    add_column :discounts, :expires_at, :datetime
  end
end
