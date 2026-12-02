# JSON do card de lead (contrato em docs/kanban-leads-plano.md). Recebe vários leads de uma vez
# para carregar associações, não lidas e inbox com poucas queries (sem N+1).
class LeadCardsBuilder
  def initialize(leads)
    @leads = leads.to_a
  end

  def perform
    return [] if @leads.empty?

    ActiveRecord::Associations::Preloader.new(
      records: @leads,
      associations: [:labels, :customer, { assignee: { avatar_attachment: :blob } },
                     { contact: { avatar_attachment: :blob } }, { conversation: :inbox }]
    ).call
    @unread = unread_counts
    @fallback_inboxes = fallback_inboxes
    @leads.map { |lead| card(lead) }
  end

  private

  def card(lead)
    conversation = lead.conversation
    {
      id: lead.id, title: lead.title, value: lead.value&.to_s, priority: lead.priority, due_on: lead.due_on,
      position: lead.position, created_at: lead.created_at.to_i,
      last_activity_at: (conversation&.last_activity_at || lead.updated_at).to_i,
      labels: lead.labels.map(&:name), unread: @unread[lead.conversation_id].to_i,
      pipeline_id: lead.pipeline_id, stage_id: lead.stage_id,
      contact: contact_json(lead.contact), customer: lead.customer && { id: lead.customer.id, name: lead.customer.name },
      conversation_id: conversation&.display_id,
      inbox: inbox_json(conversation&.inbox || @fallback_inboxes[lead.contact_id]),
      assignee: lead.assignee && { id: lead.assignee.id, name: lead.assignee.name, thumbnail: lead.assignee.avatar_url }
    }
  end

  def contact_json(contact)
    return if contact.nil?

    { id: contact.id, name: contact.name, thumbnail: contact.avatar_url, phone_number: contact.phone_number }
  end

  def inbox_json(inbox)
    inbox && { id: inbox.id, name: inbox.name, channel_type: inbox.channel_type }
  end

  # Uma query para todas as conversas. Message tem ordem padrão: reorder(nil) no agrupamento.
  def unread_counts
    ids = @leads.filter_map(&:conversation_id)
    return {} if ids.empty?

    Message.incoming.reorder(nil).joins(:conversation).where(conversation_id: ids)
           .where('messages.created_at > COALESCE(conversations.agent_last_seen_at, ?)', Time.zone.at(0))
           .group(:conversation_id).count
  end

  # Lead sem conversa vinculada: inbox da última conversa do contato.
  def fallback_inboxes
    contact_ids = @leads.select { |l| l.conversation_id.nil? }.map(&:contact_id).uniq
    return {} if contact_ids.empty?

    rows = Conversation.where(contact_id: contact_ids).reorder(nil)
                       .select('DISTINCT ON (conversations.contact_id) conversations.contact_id, conversations.inbox_id')
                       .order(Arel.sql('conversations.contact_id, conversations.last_activity_at DESC'))
                       .map { |c| [c.contact_id, c.inbox_id] }.to_h
    inboxes = Inbox.where(id: rows.values.uniq).index_by(&:id)
    rows.transform_values { |inbox_id| inboxes[inbox_id] }
  end
end
