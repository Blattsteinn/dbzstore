class CreateResponseTemplates < ActiveRecord::Migration[8.1]
  def change
    create_table :response_templates do |t|
      t.string :title, null: false
      t.text :text, null: false

      t.timestamps
    end
  end
end
