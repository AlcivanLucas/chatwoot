class RemoveKanbanColumnsFromConversations < ActiveRecord::Migration[7.1]
  def change
    remove_index :conversations, :kanban_stage_id
    remove_column :conversations, :kanban_stage_id, :bigint
    remove_column :conversations, :deal_value, :decimal, precision: 12, scale: 2
    remove_column :conversations, :kanban_due_on, :date
  end
end
