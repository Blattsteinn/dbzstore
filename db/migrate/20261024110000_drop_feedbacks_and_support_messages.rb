# Customer reviews and the support form were never used: nothing linked to the
# reviews page, and support runs over email / Discord (see the Terms).
class DropFeedbacksAndSupportMessages < ActiveRecord::Migration[8.1]
  def change
    drop_table :feedbacks do |t|
      t.references :order, null: false, foreign_key: true, index: { unique: true }
      t.text :feedback, null: false
      t.integer :rating, default: 5, null: false
      t.timestamps
      t.index :created_at
    end

    drop_table :support_messages do |t|
      t.references :order, null: false, foreign_key: true
      t.string :title
      t.string :email
      t.text :message
      t.string :status, default: "open"
      t.timestamps
      t.index :status
    end
  end
end
