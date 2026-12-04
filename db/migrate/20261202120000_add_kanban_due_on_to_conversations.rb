class AddKanbanDueOnToConversations < ActiveRecord::Migration[7.1]
  def change
    add_column :conversations, :kanban_due_on, :date
  end
end
