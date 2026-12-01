class Api::V1::Accounts::KanbanController < Api::V1::Accounts::BaseController
  CARDS_PER_STAGE = 50

  def index
    KanbanStage.seed_defaults(Current.account) if Current.account.kanban_stages.none?
    stages = Current.account.kanban_stages.to_a
    render json: { payload: stages.each_with_index.map { |stage, i| stage_json(stage, first: i.zero?) } }
  end

  def move
    conversation = visible_conversations.find_by!(display_id: params[:conversation_id])
    stage = Current.account.kanban_stages.find(params[:stage_id])
    conversation.update!(kanban_stage_id: stage.id)
    head :ok
  end

  private

  def visible_conversations
    Conversations::PermissionFilterService.new(Current.account.conversations, Current.user, Current.account).perform
  end

  # Conversas sem etapa aparecem na primeira coluna (exceto resolvidas).
  def cards_for(stage, first:)
    scope = visible_conversations
    scope = first ? scope.where(kanban_stage_id: stage.id).or(scope.where(kanban_stage_id: nil).where.not(status: :resolved)) : scope.where(kanban_stage_id: stage.id)
    scope
  end

  def stage_json(stage, first:)
    scope = cards_for(stage, first: first)
    cards = scope.includes(:contact, :inbox, :assignee).order(last_activity_at: :desc).limit(CARDS_PER_STAGE)
    { id: stage.id, name: stage.name, color: stage.color, position: stage.position,
      total: scope.count, cards: cards.map { |c| card_json(c) } }
  end

  def card_json(conversation)
    { id: conversation.display_id, status: conversation.status, inbox_id: conversation.inbox_id,
      inbox_name: conversation.inbox.name, channel_type: conversation.inbox.channel_type,
      contact_name: conversation.contact&.name, contact_thumbnail: conversation.contact&.avatar_url,
      assignee_name: conversation.assignee&.name,
      last_activity_at: conversation.last_activity_at.to_i }
  end
end
