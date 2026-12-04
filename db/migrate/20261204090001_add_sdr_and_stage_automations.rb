# docs/sdr-automacoes-plano.md: canal → funil (D60), fila do SDR (D67), automações de etapa (D65),
# motivo de perda (D64) e histórico de etapas para as métricas (D68).
class AddSdrAndStageAutomations < ActiveRecord::Migration[8.0]
  def up
    create_inbox_routes
    add_column :kanban_stages, :qualification, :boolean, default: false, null: false
    add_column :kanban_stages, :on_enter_actions, :jsonb, default: [], null: false
    add_column :leads, :lost_reason, :string
    create_lead_events
    mark_qualification_stages
  end

  def down
    drop_table :lead_events
    remove_column :leads, :lost_reason
    remove_column :kanban_stages, :on_enter_actions
    remove_column :kanban_stages, :qualification
    drop_table :kanban_inbox_routes
  end

  private

  def create_inbox_routes
    create_table :kanban_inbox_routes do |t|
      t.bigint :account_id, null: false
      t.bigint :inbox_id, null: false
      t.bigint :stage_id, null: false
      t.timestamps
    end
    add_index :kanban_inbox_routes, :account_id
    add_index :kanban_inbox_routes, :inbox_id, unique: true
    add_index :kanban_inbox_routes, :stage_id
  end

  def create_lead_events
    create_table :lead_events do |t|
      t.bigint :account_id, null: false
      t.bigint :lead_id, null: false
      t.integer :kind, null: false
      t.bigint :from_stage_id
      t.bigint :to_stage_id
      t.bigint :actor_id
      t.bigint :owner_id
      t.datetime :created_at, null: false
    end
    add_index :lead_events, [:account_id, :kind, :created_at]
    add_index :lead_events, :lead_id
  end

  # D67: a 1ª etapa de cada funil e as etapas "Qualificando" formam a fila do SDR.
  # Classe anônima: não depende do model da app. São poucas etapas por conta.
  def mark_qualification_stages
    stage_class = Class.new(ActiveRecord::Base) { self.table_name = 'kanban_stages' }
    stage_class.reset_column_information
    stages = stage_class.order(:pipeline_id, :position, :id).to_a
    first_stages = stages.group_by(&:pipeline_id).values.map(&:first)
    (first_stages + stages.select { |stage| stage.name == 'Qualificando' }).uniq.each do |stage|
      stage.update!(qualification: true)
    end
  end
end
