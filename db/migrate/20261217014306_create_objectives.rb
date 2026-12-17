class CreateObjectives < ActiveRecord::Migration[8.1]
  def change
    create_table :objectives do |t|
      t.string :title, null: false
      t.string :category, null: false, default: 'Militar'
      t.text :description, null: false
      t.references :faction, null: true, foreign_key: true
      t.references :squad, null: true, foreign_key: true
      t.boolean :completed, null: false, default: false
      t.boolean :active, null: false, default: true

      t.timestamps
    end

    add_index :objectives, [:category, :active]
  end
end