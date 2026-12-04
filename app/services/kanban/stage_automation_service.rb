# D65: executa as ações "ao entrar nesta etapa" para um lead. Ações de conversa são ignoradas
# quando o lead não tem conversa. Uma ação com erro é reportada e não impede as seguintes.
class Kanban::StageAutomationService
  ROUND_ROBIN_KEY = 'KANBAN::STAGE::%<stage_id>d::ROUND_ROBIN'.freeze

  pattr_initialize [:lead!, :stage!]

  def perform
    # O lead pode ter mudado de etapa antes do job rodar.
    return unless lead.stage_id == stage.id

    stage.on_enter_actions.each do |action|
      send(action['action_name'], action['action_params'])
    rescue StandardError => e
      ChatwootExceptionTracker.new(e, account: lead.account).capture_exception
    end
  end

  private

  # Sempre do banco: atribuir trava a linha, e o lock recusa registro com mudanças pendentes.
  def conversation
    return @conversation if defined?(@conversation)

    @conversation = lead.conversation&.reload
  end

  def account
    lead.account
  end

  def send_message(params)
    create_message(params[0], private_note: false)
  end

  def add_private_note(params)
    create_message(params[0], private_note: true)
  end

  def create_message(content, private_note:)
    return if conversation.nil? || content.blank?

    Messages::MessageBuilder.new(nil, conversation, { content: content, private: private_note }).perform
  end

  def assign_agent(params)
    agent = account.users.find_by(id: params[0])
    assign_to(agent) if agent
  end

  def assign_team(params)
    team = account.teams.find_by(id: params[0])
    return if team.nil? || conversation.nil?

    conversation.with_lock { conversation.update!(team_id: team.id) }
  end

  # D66: a vez é um contador no Redis por etapa; candidatos que podem atender a caixa da conversa.
  def round_robin_team(params)
    team = account.teams.find_by(id: params[0])
    return if team.nil?

    candidates = team.members.order(:id).to_a
    candidates &= assignable_agents.to_a if conversation
    return if candidates.empty?

    turn = Redis::Alfred.incr(format(ROUND_ROBIN_KEY, stage_id: stage.id)) - 1
    assign_to(candidates[turn % candidates.size])
  end

  def assign_to(agent)
    lead.update!(assignee: agent)
    return if conversation.nil? || assignable_agents.exclude?(agent)

    Conversations::AssignmentService.new(conversation: conversation, assignee_id: agent.id).perform
  end

  # Mesma regra das Automações do Chatwoot: membros da caixa e administradores.
  def assignable_agents
    @assignable_agents ||= account.users.where(id: conversation.inbox.members.select(:id))
                                  .or(account.users.where(id: account.administrators.select(:id)))
  end

  def add_label(params)
    labels = account.labels.where(title: params).pluck(:title)
    return if labels.empty?

    lead.update!(label_list: lead.label_list | labels)
    conversation&.add_labels(labels)
  end

  def due_in_days(params)
    lead.update!(due_on: Time.zone.today + params[0].to_i.days)
  end

  def send_webhook_event(params)
    payload = {
      event: 'kanban_lead.stage_entered',
      stage: { id: stage.id, name: stage.name, kind: stage.kind },
      lead: LeadCardsBuilder.new([lead]).perform.first,
      conversation: conversation&.webhook_data
    }
    WebhookJob.perform_later(params[0], payload)
  end
end
