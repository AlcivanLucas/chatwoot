class Api::V1::Accounts::KanbanController < Api::V1::Accounts::BaseController
  CARDS_PER_STAGE = 50

  def index
    KanbanStage.seed_defaults(Current.account) if Current.account.kanban_stages.none?
    stages = Current.account.kanban_stages.to_a
    render json: { payload: stages.each_with_index.map { |stage, i| stage_json(stage, first: i.zero?) } }
  end

  def move
    conversation = find_conversation(params[:conversation_id])
    conversation.update!(kanban_stage_id: Current.account.kanban_stages.find(params[:stage_id]).id)
    head :ok
  end

  def update_card
    conversation = find_conversation(params[:id])
    conversation.update!(params.permit(:deal_value, :priority, :kanban_due_on))
    head :ok
  end

  # Card do zero: acha/cria o contato pelo telefone e abre uma conversa na etapa.
  def create_card
    inbox = Current.account_user.administrator? ? Current.account.inboxes.find(params[:inbox_id]) : Current.user.inboxes.find(params[:inbox_id])
    contact = find_or_create_contact
    contact_inbox = ContactInboxBuilder.new(contact: contact, inbox: inbox).perform
    conversation = Conversation.create!(
      account_id: Current.account.id, inbox_id: inbox.id, contact_id: contact.id, contact_inbox_id: contact_inbox.id,
      kanban_stage_id: Current.account.kanban_stages.find(params[:stage_id]).id, deal_value: params[:deal_value].presence,
      priority: params[:priority].presence, kanban_due_on: params[:kanban_due_on].presence
    )
    render json: { id: conversation.display_id }
  end

  private

  def find_conversation(display_id)
    visible_conversations.find_by!(display_id: display_id)
  end

  def find_or_create_contact
    phone = "+#{params[:phone_number].to_s.gsub(/\D/, '')}"
    Current.account.contacts.find_by(phone_number: phone) ||
      Current.account.contacts.create!(name: params[:name].presence || phone, phone_number: phone)
  end

  def visible_conversations
    Conversations::PermissionFilterService.new(Current.account.conversations, Current.user, Current.account).perform
  end

  def filtered_conversations
    scope = visible_conversations
    scope = scope.where(assignee_id: params[:assignee_id]) if params[:assignee_id].present?
    scope = scope.where(inbox_id: params[:inbox_id]) if params[:inbox_id].present?
    scope
  end

  # Conversas sem etapa aparecem na primeira coluna (exceto resolvidas).
  def cards_for(stage, first:)
    scope = filtered_conversations
    return scope.where(kanban_stage_id: stage.id) unless first

    scope.where(kanban_stage_id: stage.id).or(scope.where(kanban_stage_id: nil).where.not(status: :resolved))
  end

  def stage_json(stage, first:)
    scope = cards_for(stage, first: first)
    cards = scope.includes(:contact, :inbox, :assignee).order(last_activity_at: :desc).limit(CARDS_PER_STAGE).to_a
    unread = unread_counts(cards)
    { id: stage.id, name: stage.name, color: stage.color, position: stage.position,
      total: scope.count, value: scope.sum(:deal_value), cards: cards.map { |c| card_json(c, unread[c.id].to_i) } }
  end

  # Uma query só para todos os cards da coluna (sem N+1).
  def unread_counts(cards)
    Message.incoming.reorder(nil).joins(:conversation).where(conversation_id: cards.map(&:id))
           .where('messages.created_at > COALESCE(conversations.agent_last_seen_at, ?)', Time.zone.at(0))
           .group(:conversation_id).count
  end

  def card_json(conversation, unread)
    { id: conversation.display_id, status: conversation.status, priority: conversation.priority,
      deal_value: conversation.deal_value, due_on: conversation.kanban_due_on, unread: unread, inbox_id: conversation.inbox_id,
      inbox_name: conversation.inbox.name, channel_type: conversation.inbox.channel_type,
      contact_name: conversation.contact&.name, contact_thumbnail: conversation.contact&.avatar_url,
      assignee_id: conversation.assignee_id, assignee_name: conversation.assignee&.name,
      assignee_thumbnail: conversation.assignee&.avatar_url,
      last_activity_at: conversation.last_activity_at.to_i }
  end
end
