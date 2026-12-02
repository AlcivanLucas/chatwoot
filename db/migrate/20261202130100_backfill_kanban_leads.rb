# D5: cria o "Pipeline de Vendas" com as etapas existentes e converte as conversas
# que estavam no Kanban (e as não resolvidas sem etapa, exceto grupos) em leads.
# Classes leves: não depende dos models da app.
class BackfillKanbanLeads < ActiveRecord::Migration[7.1]
  class Pipeline < ActiveRecord::Base
    self.table_name = 'kanban_pipelines'
  end

  class Stage < ActiveRecord::Base
    self.table_name = 'kanban_stages'
  end

  class Lead < ActiveRecord::Base
    self.table_name = 'leads'
  end

  class Conversation < ActiveRecord::Base
    self.table_name = 'conversations'
  end

  OPEN = 0
  WON = 1
  LOST = 2
  RESOLVED = 1

  def up
    Stage.reset_column_information
    Stage.distinct.pluck(:account_id).each { |account_id| backfill_account(account_id) }
    change_column_null :kanban_stages, :pipeline_id, false
  end

  def down
    change_column_null :kanban_stages, :pipeline_id, true
    Lead.delete_all
    Stage.update_all(pipeline_id: nil, kind: OPEN)
    Pipeline.delete_all
  end

  private

  def backfill_account(account_id)
    pipeline = Pipeline.create!(account_id: account_id, name: 'Pipeline de Vendas', position: 0)
    stages = Stage.where(account_id: account_id).order(:position, :id).to_a
    stages.each { |stage| stage.update!(pipeline_id: pipeline.id, kind: kind_for(stage.name)) }

    contacts_with_lead = Set.new
    stages.each do |stage|
      conversations(account_id).where(kanban_stage_id: stage.id).each_with_index do |conv, i|
        create_lead(pipeline, stage, conv, i)
        contacts_with_lead << conv.contact_id
      end
    end

    first = stages.first
    pos = Lead.where(stage_id: first.id).count
    conversations(account_id).where(kanban_stage_id: nil).where.not(status: RESOLVED).each do |conv|
      next if contacts_with_lead.include?(conv.contact_id)

      create_lead(pipeline, first, conv, pos)
      contacts_with_lead << conv.contact_id
      pos += 1
    end
  end

  # Mais recentes primeiro; ignora grupos de WhatsApp e conversas sem contato.
  def conversations(account_id)
    Conversation.where(account_id: account_id).where.not(contact_id: nil)
                .joins('INNER JOIN contacts ON contacts.id = conversations.contact_id')
                .where("contacts.identifier IS NULL OR contacts.identifier NOT LIKE '%@g.us'")
                .select('conversations.*, contacts.name AS contact_name')
                .order(last_activity_at: :desc)
  end

  def create_lead(pipeline, stage, conv, position)
    Lead.create!(
      account_id: pipeline.account_id, pipeline_id: pipeline.id, stage_id: stage.id, contact_id: conv.contact_id,
      conversation_id: conv.id, assignee_id: conv.assignee_id, title: conv.contact_name.presence || "Conversa ##{conv.display_id}",
      value: conv.deal_value, priority: conv.priority, due_on: conv.kanban_due_on, position: position,
      closed_at: stage.kind == OPEN ? nil : conv.updated_at
    )
  end

  # D11: etapas existentes chamadas "Ganho"/"Perdido" viram won/lost.
  def kind_for(name)
    case name.to_s.downcase
    when /\Aganh/ then WON
    when /\Aperd/ then LOST
    else OPEN
    end
  end
end
