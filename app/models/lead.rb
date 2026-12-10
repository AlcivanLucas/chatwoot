# == Schema Information
#
# Table name: leads
#
#  id              :bigint           not null, primary key
#  closed_at       :datetime
#  due_on          :date
#  lost_reason     :string
#  position        :integer          default(0), not null
#  priority        :integer
#  title           :string           not null
#  value           :decimal(12, 2)
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  account_id      :bigint           not null
#  assignee_id     :bigint
#  contact_id      :bigint           not null
#  conversation_id :bigint
#  customer_id     :bigint
#  pipeline_id     :bigint           not null
#  stage_id        :bigint           not null
#
# Indexes
#
#  index_leads_on_account_id             (account_id)
#  index_leads_on_assignee_id            (assignee_id)
#  index_leads_on_contact_id             (contact_id)
#  index_leads_on_conversation_id        (conversation_id)
#  index_leads_on_customer_id            (customer_id)
#  index_leads_on_pipeline_id            (pipeline_id)
#  index_leads_on_stage_id_and_position  (stage_id,position)
#
# Lead (D1): oportunidade de venda de um contato. A conversa é vínculo opcional.
class Lead < ApplicationRecord
  include Labelable
  include KanbanPositionable

  class StageNotFound < StandardError; end

  belongs_to :account
  belongs_to :pipeline, class_name: 'KanbanPipeline', inverse_of: :leads
  belongs_to :stage, class_name: 'KanbanStage', inverse_of: :leads
  belongs_to :contact
  belongs_to :customer, optional: true
  belongs_to :conversation, optional: true
  belongs_to :assignee, class_name: 'User', optional: true
  has_many :events, class_name: 'LeadEvent', dependent: :delete_all

  enum :priority, { low: 0, medium: 1, high: 2, urgent: 3 }, validate: { allow_nil: true }

  validates :title, presence: true
  validates :lost_reason, length: { maximum: 255 }

  before_validation :sync_denormalized_fields
  before_validation :sync_stage_fields, if: :stage_assigned?
  after_save :record_stage_entry, if: :saved_change_to_stage_id?
  after_commit :enqueue_stage_automations

  scope :open_stage, -> { joins(:stage).where(kanban_stages: { kind: KanbanStage.kinds[:open] }) }

  # D62: conversa criada ou reaberta. Se o contato já tem lead aberto no funil da caixa, a conversa
  # passa a ser a do lead; senão nasce um lead na etapa de entrada. Grupos de WhatsApp não geram lead.
  # O lock no contato evita dois leads quando os eventos de criação e abertura chegam juntos.
  def self.sync_for_conversation(conversation)
    contact = conversation.contact
    return if contact.nil? || contact.identifier.to_s.end_with?('@g.us')

    # Regra com o ViaLog primeiro (consulta HTTP fora do lock); senão, a rota do canal.
    stage = LeadRoutingRule.stage_for(conversation) || KanbanPipeline.entry_stage_for(conversation.inbox)
    contact.with_lock do
      lead = where(contact_id: contact.id, pipeline_id: stage.pipeline_id).open_stage.order(created_at: :desc).first
      if lead.nil?
        create_for_conversation!(conversation, stage)
      elsif lead.conversation_id != conversation.id
        lead.update!(conversation: conversation)
      end
    end
  end

  def self.create_for_conversation!(conversation, stage)
    contact = conversation.contact
    create!(account_id: conversation.account_id, stage: stage, contact: contact, conversation: conversation,
            assignee_id: conversation.assignee_id, title: contact.name.presence || contact.phone_number.presence || 'Lead')
  end

  # Item 1: o responsável do lead acompanha o da conversa (rodízio ou troca manual).
  def self.follow_conversation_assignee(conversation)
    where(conversation_id: conversation.id).open_stage.find_each do |lead|
      lead.update!(assignee_id: conversation.assignee_id) if lead.assignee_id != conversation.assignee_id
    end
  end

  # D8: arrastar reposiciona dentro da etapa de destino.
  def move_to!(new_stage, index)
    transaction do
      update!(stage: new_stage)
      ids = Lead.where(stage_id: new_stage.id).where.not(id: id).order(:position, :id).pluck(:id)
      ids.insert(index.to_i.clamp(0, ids.size), id)
      Lead.where(stage_id: new_stage.id).reorder_by_ids!(ids)
    end
    reload
  end

  # D63: fecha o lead na primeira etapa Ganho/Perdido do funil.
  def close!(result, lost_reason: nil, value: nil)
    target = pipeline.stages.find_by(kind: result)
    raise StageNotFound, result if target.nil?

    self.lost_reason = lost_reason if target.lost?
    self.value = value if value.present?
    move_to!(target, 0)
  end

  # D68: qualificar = passar para a primeira etapa aberta fora da fila do SDR.
  def qualify!
    target = pipeline.stages.find_by(kind: :open, qualification: false)
    raise StageNotFound, 'qualified' if target.nil?

    move_to!(target, 0)
  end

  private

  def sync_denormalized_fields
    self.customer_id = contact&.customer_id if new_record? || contact_id_changed?
    # D8: novos leads entram no topo.
    self.position = (Lead.where(stage_id: stage_id).minimum(:position) || 0) - 1 if new_record? && stage_id
  end

  def stage_assigned?
    stage.present? && (new_record? || stage_id_changed?)
  end

  # D7: won/lost preenche closed_at; voltar para open limpa. Motivo de perda só vale em Perdido (D64).
  def sync_stage_fields
    self.pipeline_id = stage.pipeline_id
    self.closed_at = stage.open? ? nil : (closed_at || Time.current)
    self.lost_reason = nil unless stage.lost?
  end

  # D68: histórico para as métricas do SDR; o responsável é o de antes desta gravação.
  def record_stage_entry
    created = saved_change_to_id?
    from_stage = created ? nil : KanbanStage.find_by(id: stage_id_before_last_save)
    kinds = created ? ['created'] : LeadEvent.kinds_for_stage_change(from_stage, stage)
    owner_id = created ? assignee_id : assignee_id_before_last_save
    kinds.each do |kind|
      events.create!(account_id: account_id, kind: kind, from_stage_id: from_stage&.id, to_stage_id: stage_id,
                     actor_id: Current.user&.id, owner_id: owner_id)
    end
    @entered_stage_id = stage_id
  end

  # D65: automações da etapa rodam fora da requisição, depois do commit.
  def enqueue_stage_automations
    entered_stage_id = @entered_stage_id
    @entered_stage_id = nil
    return if entered_stage_id.nil? || destroyed?
    return if KanbanStage.find_by(id: entered_stage_id)&.on_enter_actions.blank?

    Kanban::StageAutomationJob.perform_later(id, entered_stage_id)
  end
end
