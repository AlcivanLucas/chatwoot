class KanbanLeadListener < BaseListener
  # D4. Erro aqui não pode impedir os listeners seguintes (o Wisper para na exceção).
  def conversation_created(event)
    conversation = event.data[:conversation]
    Lead.auto_create_for(conversation)
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: conversation&.account).capture_exception
  end
end
