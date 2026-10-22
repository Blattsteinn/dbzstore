class CreateSerials < ActiveRecord::Migration[8.1]
  # Unique codes held by the variants of a product whose deliverables are "serial";
  # each serial is one unit of that variant's stock.
  def change
    create_table :serials do |t|
      t.references :variant, null: false, foreign_key: true
      t.text :code, null: false

      t.timestamps
    end
    add_index :serials, [:variant_id, :code], unique: true
  end
end
