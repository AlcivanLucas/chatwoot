# == Schema Information
#
# Table name: leads
#
#  id              :bigint           not null, primary key
#  closed_at       :datetime
#  due_on          :date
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
# Lead (D1): oportunidade de venda de um contato. A conversa é vínculo opcional.
class Lead < ApplicationRecord
  include Labelable
  include KanbanPositionable

  belongs_to :account
  belongs_to :pipeline, class_name: 'KanbanPipeline', inverse_of: :leads
  belongs_to :stage, class_name: 'KanbanStage', inverse_of: :leads
  belongs_to :contact
  belongs_to :customer, optional: true
  belongs_to :conversation, optional: true
  belongs_to :assignee, class_name: 'User', optional: true

  enum :priority, { low: 0, medium: 1, high: 2, urgent: 3 }, validate: { allow_nil: true }

  validates :title, presence: true

  before_validation :sync_denormalized_fields

  scope :open_stage, -> { joins(:stage).where(kanban_stages: { kind: KanbanStage.kinds[:open] }) }

  # D4: conversa nova de contato sem lead aberto vira lead no primeiro funil. Grupos não.
  def self.auto_create_for(conversation)
    contact = conversation.contact
    return if contact.nil? || contact.identifier.to_s.end_with?('@g.us')
    return if where(contact_id: contact.id).open_stage.exists?

    stage = KanbanPipeline.ensure_default!(conversation.account).stages.first
    create!(account_id: conversation.account_id, stage: stage, contact: contact, conversation: conversation,
            assignee_id: conversation.assignee_id, title: contact.name.presence || contact.phone_number.presence || 'Lead')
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

  private

  def sync_denormalized_fields
    self.pipeline_id = stage.pipeline_id if stage
    self.customer_id = contact&.customer_id if new_record? || contact_id_changed?
    # D8: novos leads entram no topo.
    self.position = (Lead.where(stage_id: stage_id).minimum(:position) || 0) - 1 if new_record? && stage_id
    # D7: won/lost preenche closed_at; voltar para open limpa.
    self.closed_at = stage.open? ? nil : (closed_at || Time.current) if stage && (new_record? || stage_id_changed?)
  end
end
