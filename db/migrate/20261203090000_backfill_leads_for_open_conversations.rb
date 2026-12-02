# Corrige o backfill de 20261202130100, que só rodava para contas que já tinham
# etapas do Kanban antigo (em produção não havia, então as conversas abertas não
# viraram leads). Idempotente: um lead por contato, só para contatos sem lead,
# ignorando grupos de WhatsApp e conversas resolvidas. Classes leves de propósito.
class BackfillLeadsForOpenConversations < ActiveRecord::Migration[7.1]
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

  RESOLVED = 1
  DEFAULT_STAGES = [['Novo', '#1f93ff', 0], ['Qualificando', '#f5b800', 0], ['Proposta enviada', '#8b5cf6', 0],
                    ['Negociação', '#f97316', 0], ['Ganho', '#10b981', 1], ['Perdido', '#ef4444', 2]].freeze

  def up
    Conversation.where.not(status: RESOLVED).distinct.pluck(:account_id).each { |account_id| backfill_account(account_id) }
  end

  def down; end

  private

  def backfill_account(account_id)
    stage = first_stage(account_id)
    with_lead = Lead.where(account_id: account_id).distinct.pluck(:contact_id).to_set
    candidates = open_conversations(account_id).reject { |conv| with_lead.include?(conv.contact_id) }
                                               .uniq(&:contact_id)
    return if candidates.empty?

    # Recentes no topo: desloca os leads existentes da etapa e numera a partir de 0.
    Lead.where(stage_id: stage.id).update_all(['position = position + ?', candidates.size])
    candidates.each_with_index do |conv, i|
      Lead.create!(account_id: account_id, pipeline_id: stage.pipeline_id, stage_id: stage.id,
                   contact_id: conv.contact_id, conversation_id: conv.id, assignee_id: conv.assignee_id,
                   title: conv.contact_name.presence || "Conversa ##{conv.display_id}",
                   priority: conv.priority, position: i)
    end
  end

  def first_stage(account_id)
    pipeline = Pipeline.where(account_id: account_id).order(:position, :id).first ||
               Pipeline.create!(account_id: account_id, name: 'Pipeline de Vendas', position: 0)
    stage = Stage.where(pipeline_id: pipeline.id).order(:position, :id).first
    return stage if stage

    DEFAULT_STAGES.each_with_index do |(name, color, kind), i|
      Stage.create!(account_id: account_id, pipeline_id: pipeline.id, name: name, color: color, kind: kind, position: i)
    end
    Stage.where(pipeline_id: pipeline.id).order(:position, :id).first
  end

  def open_conversations(account_id)
    Conversation.where(account_id: account_id).where.not(status: RESOLVED).where.not(contact_id: nil)
                .joins('INNER JOIN contacts ON contacts.id = conversations.contact_id')
                .where("contacts.identifier IS NULL OR contacts.identifier NOT LIKE '%@g.us'")
                .select('conversations.*, contacts.name AS contact_name')
                .order(last_activity_at: :desc).to_a
  end
end
