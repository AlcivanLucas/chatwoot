# Erro aqui não pode impedir os listeners seguintes (o Wisper para na exceção).
class KanbanLeadListener < BaseListener
  # D62: conversa nova gera ou atualiza o lead do funil da caixa.
  def conversation_created(event)
    sync_lead(event.data[:conversation])
  end

  # D62: contato que volta a escrever reabre a conversa; sem lead aberto, nasce um novo.
  def conversation_opened(event)
    sync_lead(event.data[:conversation])
  end

  # Item 1: o lead acompanha o responsável da conversa.
  def assignee_changed(event)
    conversation = event.data[:conversation]
    Lead.follow_conversation_assignee(conversation)
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: conversation&.account).capture_exception
  end

  private

  def sync_lead(conversation)
    # Com regras do ViaLog, a consulta HTTP vai para um job próprio.
    return Leads::AutoCreateJob.perform_later(conversation.id) if LeadRoutingRule.exists?(account_id: conversation.account_id)

    Lead.sync_for_conversation(conversation)
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: conversation&.account).capture_exception
  end
end
