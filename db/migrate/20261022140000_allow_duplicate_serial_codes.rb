class AllowDuplicateSerialCodes < ActiveRecord::Migration[8.1]
  # The same code may be added several times (each copy is one unit of stock),
  # e.g. the NOCODE test serial or a code that is genuinely sold more than once.
  def change
    remove_index :serials, [:variant_id, :code], unique: true
  end
end
