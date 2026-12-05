# == Schema Information
#
# Table name: lead_routing_rules
#
#  id              :bigint           not null, primary key
#  position        :integer          default(0), not null
#  vialog_customer :boolean          not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  account_id      :bigint           not null
#  inbox_id        :bigint
#  stage_id        :bigint           not null
#
# Indexes
#
#  index_lead_routing_rules_on_account_id  (account_id)
#  index_lead_routing_rules_on_inbox_id    (inbox_id)
#  index_lead_routing_rules_on_stage_id    (stage_id)
#
# Regra de entrada com o ViaLog: "se o contato (não) for cliente no ViaLog, e a
# conversa vier deste canal (ou de qualquer um), o lead entra nesta etapa".
# Vale antes da rota do canal (KanbanInboxRoute, D60); a primeira regra que
# combinar, na ordem definida, decide. Sem regra que combine, segue a rota.
class LeadRoutingRule < ApplicationRecord
  include KanbanPositionable

  belongs_to :account
  belongs_to :stage, class_name: 'KanbanStage', inverse_of: :routing_rules
  belongs_to :inbox, optional: true

  validates :vialog_customer, inclusion: { in: [true, false] }
  validate :records_belong_to_account

  def self.stage_for(conversation)
    rules = where(account_id: conversation.account_id).where(inbox_id: [nil, conversation.inbox_id])
                                                     .order(:position, :id).includes(:stage).to_a
    return if rules.empty?

    # Uma consulta ao ViaLog por conversa, só quando há regra para o canal.
    customer = vialog_customer?(conversation)
    rules.find { |rule| rule.vialog_customer == customer }&.stage
  end

  # true/false; nil se não der para saber (app ViaLog desativado, sem telefone ou
  # ViaLog fora do ar). Com nil, nenhuma regra combina e vale a rota do canal.
  def self.vialog_customer?(conversation)
    hook = conversation.account.hooks.enabled.find_by(app_id: 'vialog')
    phone = Integrations::Vialog::Client.phone_for(conversation.contact)
    return if hook.nil? || phone.blank?

    Rails.cache.fetch(['vialog_cliente', conversation.account_id, phone], expires_in: 10.minutes) do
      Integrations::Vialog::Client.new(hook).cliente?(phone)
    end
  rescue Integrations::Vialog::Client::Error => e
    Rails.logger.warn("[lead_routing] ViaLog indisponível para a conversa #{conversation.id}: #{e.message}")
    nil
  end

  private

  def records_belong_to_account
    errors.add(:stage_id, :invalid) if stage && stage.account_id != account_id
    errors.add(:inbox_id, :invalid) if inbox && inbox.account_id != account_id
  end
end
