class CreateKanbanPipelinesCustomersLeads < ActiveRecord::Migration[7.1]
  def change
    create_table :kanban_pipelines do |t|
      t.references :account, null: false, index: true
      t.string :name, null: false
      t.integer :position, null: false, default: 0
      t.timestamps
    end

    # pipeline_id fica obrigatório na migration de backfill, depois de preenchido.
    add_reference :kanban_stages, :pipeline, index: true
    add_column :kanban_stages, :kind, :integer, null: false, default: 0

    create_table :customers do |t|
      t.references :account, null: false, index: true
      t.string :name, null: false
      t.string :email
      t.string :phone_number
      t.text :notes
      t.timestamps
    end
    add_reference :contacts, :customer, index: true

    create_table :leads do |t|
      t.references :account, null: false, index: true
      t.references :pipeline, null: false, index: true
      t.references :stage, null: false, index: false
      t.references :contact, null: false, index: true
      t.references :customer, index: true
      t.references :conversation, index: true
      t.references :assignee, index: true
      t.string :title, null: false
      t.decimal :value, precision: 12, scale: 2
      t.integer :priority
      t.date :due_on
      t.integer :position, null: false, default: 0
      t.datetime :closed_at
      t.timestamps
    end
    add_index :leads, [:stage_id, :position]
  end
end
