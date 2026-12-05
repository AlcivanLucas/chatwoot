# Lead da conversa quando a conta tem regras com o ViaLog: a consulta ao ViaLog
# roda neste job, e não no EventDispatcherJob, para não atrasar webhooks e
# notificações do mesmo evento.
class Leads::AutoCreateJob < ApplicationJob
  queue_as :medium

  def perform(conversation_id)
    conversation = Conversation.find_by(id: conversation_id)
    Lead.sync_for_conversation(conversation) if conversation
  end
end
