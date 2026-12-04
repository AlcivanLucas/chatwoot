class CreateKanbanStages < ActiveRecord::Migration[7.1]
  def change
    create_table :kanban_stages do |t|
      t.references :account, null: false, index: true
      t.string :name, null: false
      t.string :color, null: false, default: '#1f93ff'
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    add_column :conversations, :kanban_stage_id, :bigint
    add_index :conversations, :kanban_stage_id
    add_column :conversations, :deal_value, :decimal, precision: 12, scale: 2
  end
end
