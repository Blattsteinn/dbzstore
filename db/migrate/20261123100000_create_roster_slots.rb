# Game page hero roster: up to three featured slots per game, each with its own
# uploaded art and the product it links to (set in the admin's game editor).
class CreateRosterSlots < ActiveRecord::Migration[8.1]
  def change
    create_table :roster_slots do |t|
      t.references :game, null: false, foreign_key: true
      t.references :product, foreign_key: { on_delete: :nullify }
      t.integer :position, null: false
      t.timestamps
    end

    add_index :roster_slots, [:game_id, :position], unique: true
  end
end
