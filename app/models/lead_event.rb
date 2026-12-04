# == Schema Information
#
# Table name: lead_events
#
#  id            :bigint           not null, primary key
#  kind          :integer          not null
#  created_at    :datetime         not null
#  account_id    :bigint           not null
#  actor_id      :bigint
#  from_stage_id :bigint
#  lead_id       :bigint           not null
#  owner_id      :bigint
#  to_stage_id   :bigint
#
# Indexes
#
#  index_lead_events_on_account_id_and_kind_and_created_at  (account_id,kind,created_at)
#  index_lead_events_on_lead_id                             (lead_id)
#
# D68: histórico de etapas do lead. `owner` é o responsável do lead no momento do evento
# (quem recebe o crédito nas métricas do SDR); `actor` é quem fez a mudança (nil = sistema).
class LeadEvent < ApplicationRecord
  belongs_to :account
  belongs_to :lead
  belongs_to :from_stage, class_name: 'KanbanStage', optional: true
  belongs_to :to_stage, class_name: 'KanbanStage', optional: true
  belongs_to :actor, class_name: 'User', optional: true
  belongs_to :owner, class_name: 'User', optional: true

  enum :kind, { created: 0, moved: 1, qualified: 2, disqualified: 3, won: 4, lost: 5 }, validate: true

  # Tipos de evento de uma mudança de etapa. Da qualificação direto para Ganho conta como
  # qualificado e ganho.
  def self.kinds_for_stage_change(from_stage, to_stage)
    return [from_stage&.qualification? ? 'disqualified' : 'lost'] if to_stage.lost?

    kinds = []
    kinds << 'qualified' if qualification_exit?(from_stage, to_stage)
    kinds << 'won' if to_stage.won?
    kinds.presence || ['moved']
  end

  def self.qualification_exit?(from_stage, to_stage)
    from_stage.present? && from_stage.qualification? && !to_stage.qualification?
  end
end
